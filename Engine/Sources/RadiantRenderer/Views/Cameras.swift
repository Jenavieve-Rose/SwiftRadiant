// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
public import RadiantGeometry
public import RadiantMap
import simd

/// The viewer of the 3D view.
///
/// ```swift
/// var camera = PerspectiveCamera(position: [0, 0, 64], yaw: 90)
/// camera.look(at: shapes.box, aspect: 16 / 9)
/// ```
public struct PerspectiveCamera: Equatable, Sendable {
    /// The distance to the nearest thing that is drawn, in the map's units.
    static let nearest = 1.0

    /// Where the viewer is.
    public var position: MapPoint

    /// The direction the viewer looks in, in degrees counterclockwise from the map's x axis.
    public var yaw: Double

    /// How far up the viewer looks, in degrees, from −90 to 90.
    public var pitch: Double {
        didSet { pitch = min(90, max(-90, pitch)) }
    }

    /// The angle the view spans from left to right in a window of 4 to 3, in degrees, as the games count it.
    public var fieldOfView = 90.0

    /// Creates a camera.
    ///
    /// - Parameters:
    ///   - position: Where the viewer is.
    ///   - yaw: The direction in degrees.
    ///   - pitch: How far up, in degrees.
    public init(position: MapPoint = .zero, yaw: Double = 0, pitch: Double = 0) {
        self.position = position
        self.yaw = yaw
        self.pitch = min(90, max(-90, pitch))
    }

    /// The direction the viewer looks in.
    public var forward: SIMD3<Double> {
        let (turn, rise) = (yaw * .pi / 180, pitch * .pi / 180)
        return SIMD3(cos(turn) * cos(rise), sin(turn) * cos(rise), sin(rise))
    }

    /// The direction to the viewer's right.
    public var right: SIMD3<Double> {
        let turn = yaw * .pi / 180
        return SIMD3(sin(turn), -cos(turn), 0)
    }

    /// The direction to the top of the view.
    public var up: SIMD3<Double> { simd_cross(right, forward) }

    /// Half the view's height at a distance of 1.
    private var halfHeight: Double { tan(fieldOfView * .pi / 360) * 0.75 }

    /// Returns the matrix that puts the map's points in the view.
    ///
    /// Depth runs from 1 at the nearest to 0 at no end, which keeps it exact far away.
    ///
    /// - Parameter aspect: The view's width divided by its height.
    /// - Returns: The matrix.
    func clip(aspect: Double) -> simd_float4x4 {
        let (right, up, forward) = (right, up, forward)
        let (x, y) = (right / (halfHeight * aspect), up / halfHeight)
        let columns = (0..<3).map { SIMD4<Float>(Float(x[$0]), Float(y[$0]), 0, Float(forward[$0])) }
        let last = SIMD4<Float>(
            Float(-simd_dot(x, position)), Float(-simd_dot(y, position)), Float(Self.nearest),
            Float(-simd_dot(forward, position)))
        return simd_float4x4(columns[0], columns[1], columns[2], last)
    }

    /// Returns the line from the viewer through a place in the view.
    ///
    /// - Parameters:
    ///   - place: The place, from −1 to 1 to the right and up.
    ///   - aspect: The view's width divided by its height.
    /// - Returns: The line.
    public func ray(through place: SIMD2<Double>, aspect: Double) -> PickRay? {
        let across = right * (place.x * halfHeight * aspect)
        return PickRay(origin: position, direction: forward + across + up * (place.y * halfHeight))
    }

    /// Returns the place in the view of a point in the map.
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - aspect: The view's width divided by its height.
    /// - Returns: The place, from −1 to 1 to the right and up, or `nil` when the point is behind the viewer.
    public func place(of point: MapPoint, aspect: Double) -> SIMD2<Double>? {
        let offset = point - position
        let depth = simd_dot(offset, forward)
        guard depth > Self.nearest else { return nil }
        return SIMD2(simd_dot(offset, right) / aspect, simd_dot(offset, up)) / (halfHeight * depth)
    }

    /// Returns the camera moved back or forth, without turning, until a box fills the view.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - aspect: The view's width divided by its height.
    /// - Returns: The camera.
    public func looking(at box: MapBox, aspect: Double) -> PerspectiveCamera {
        guard !box.isEmpty else { return self }
        var camera = self
        let radius = max(16, simd_length(box.size) / 2)
        let half = halfHeight * min(1, aspect)
        camera.position = box.center - forward * (radius / sin(atan(half)))
        return camera
    }
}

/// The viewer of a flat view.
public struct FlatCamera: Equatable, Sendable {
    /// The smallest and largest ``scale``.
    public static let scales = 0.004...64.0

    /// The place in the middle of the view: to the right, and up.
    public var center: SIMD2<Double>

    /// The number of points on the screen for each unit of the map.
    public var scale: Double {
        didSet { scale = min(Self.scales.upperBound, max(Self.scales.lowerBound, scale)) }
    }

    /// Creates a camera.
    ///
    /// - Parameters:
    ///   - center: The place in the middle.
    ///   - scale: The points for each unit.
    public init(center: SIMD2<Double> = .zero, scale: Double = 1) {
        self.center = center
        self.scale = min(Self.scales.upperBound, max(Self.scales.lowerBound, scale))
    }

    /// Returns the place in the map at a place in the view.
    ///
    /// - Parameters:
    ///   - place: The place, from −1 to 1 to the right and up.
    ///   - size: The view's size in points.
    /// - Returns: The place in the map: to the right, and up.
    public func point(at place: SIMD2<Double>, size: SIMD2<Double>) -> SIMD2<Double> {
        center + place * size / 2 / scale
    }

    /// Returns the place in the view of a place in the map.
    ///
    /// - Parameters:
    ///   - point: The place in the map: to the right, and up.
    ///   - size: The view's size in points.
    /// - Returns: The place, from −1 to 1 to the right and up.
    public func place(of point: SIMD2<Double>, size: SIMD2<Double>) -> SIMD2<Double> {
        (point - center) * scale * 2 / size
    }

    /// Changes the scale around a place that stays where it is.
    ///
    /// - Parameters:
    ///   - factor: What to multiply the scale by.
    ///   - place: The place, from −1 to 1 to the right and up.
    ///   - size: The view's size in points.
    public mutating func zoom(by factor: Double, around place: SIMD2<Double>, size: SIMD2<Double>) {
        let fixed = point(at: place, size: size)
        scale *= factor
        center = fixed - place * size / 2 / scale
    }

    /// Returns the camera that shows a box with some room around it.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - axis: The view.
    ///   - size: The view's size in points.
    /// - Returns: The camera.
    public func looking(at box: MapBox, in axis: FlatAxis, size: SIMD2<Double>) -> FlatCamera {
        guard !box.isEmpty else { return self }
        let (low, high) = (axis.flatten(box.minimum), axis.flatten(box.maximum))
        let extent = pointwiseMax(high - low, SIMD2(16, 16))
        let fit = size / extent * 0.8
        return FlatCamera(center: (low + high) / 2, scale: min(fit.x, fit.y))
    }

    /// Returns the matrix that puts the map's points in the view.
    ///
    /// - Parameters:
    ///   - axis: The view.
    ///   - size: The view's size in points.
    /// - Returns: The matrix, which puts every point at one depth.
    func clip(axis: FlatAxis, size: SIMD2<Double>) -> simd_float4x4 {
        var matrix = simd_float4x4(0)
        matrix[axis.across][0] = Float(2 * scale / size.x)
        matrix[axis.up][1] = Float(2 * scale / size.y)
        matrix[3] = SIMD4(
            Float(-center.x * 2 * scale / size.x), Float(-center.y * 2 * scale / size.y), 0.5, 1)
        return matrix
    }
}
