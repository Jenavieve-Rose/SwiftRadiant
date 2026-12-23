// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParseRawBrush, id's q3map/map.c

/// Three points on a face's plane, in the order whose normal points out of the brush.
public struct MapPlanePoints: Hashable, Sendable {
    /// The first point.
    public var first: MapPoint

    /// The second point.
    public var second: MapPoint

    /// The third point.
    public var third: MapPoint

    /// Creates the points.
    ///
    /// - Parameters:
    ///   - first: The first point.
    ///   - second: The second point.
    ///   - third: The third point.
    public init(_ first: MapPoint, _ second: MapPoint, _ third: MapPoint) {
        self.first = first
        self.second = second
        self.third = third
    }

    /// Returns the points after a change to each.
    ///
    /// ```swift
    /// face.points = face.points.map { $0 + [64, 0, 0] }
    /// ```
    ///
    /// - Parameter transform: Returns a point's new place.
    /// - Returns: The new points, in the same order.
    public func map(_ transform: (MapPoint) -> MapPoint) -> MapPlanePoints {
        MapPlanePoints(transform(first), transform(second), transform(third))
    }
}

/// How a texture lies on a face, in one of the three ways a map file can say it.
public enum MapFaceProjection: Hashable, Sendable {
    /// A shift, a rotation and a scale along the axis nearest to the face.
    case standard(MapTextureProjection)

    /// Two axes of the face's own.
    case valve(MapValveProjection)

    /// A matrix from the face's plane to the texture.
    case primitive(MapTextureMatrix)

    /// The format of a file with such faces.
    public var format: MapFormat {
        switch self {
        case .standard: .standard
        case .valve: .valve
        case .primitive: .brushPrimitives
        }
    }
}

/// How a texture lies on a face in Valve's version 220 format.
///
/// The file has `[ x y z shift ]` for each axis, then the rotation and the scale. The rotation is only for the
/// editor: the axes are already turned.
public struct MapValveProjection: Hashable, Sendable {
    /// The direction in the map in which the texture's columns run.
    public var horizontal: SIMD3<Double>

    /// The direction in the map in which the texture's rows run.
    public var vertical: SIMD3<Double>

    /// The shift along each axis, in texels.
    public var shift: SIMD2<Double>

    /// The rotation in degrees that the editor shows.
    public var rotation: Double

    /// The scale along each axis.
    public var scale: SIMD2<Double>

    /// Creates a projection.
    ///
    /// - Parameters:
    ///   - horizontal: The direction of the texture's columns.
    ///   - vertical: The direction of the texture's rows.
    ///   - shift: The shift along each axis.
    ///   - rotation: The rotation the editor shows.
    ///   - scale: The scale along each axis.
    public init(
        horizontal: SIMD3<Double>, vertical: SIMD3<Double>, shift: SIMD2<Double>, rotation: Double,
        scale: SIMD2<Double>
    ) {
        self.horizontal = horizontal
        self.vertical = vertical
        self.shift = shift
        self.rotation = rotation
        self.scale = scale
    }
}

/// How a texture lies on a face of a brush primitive (`texMat`, `ParseRawBrush`, `q3map/map.c`).
///
/// Each row gives a texture coordinate from a point's place on the plane: two factors, then a shift.
public struct MapTextureMatrix: Hashable, Sendable {
    /// The row for the texture's S coordinate.
    public var s: SIMD3<Double>

    /// The row for the texture's T coordinate.
    public var t: SIMD3<Double>

    /// Creates a matrix.
    ///
    /// - Parameters:
    ///   - s: The row for S.
    ///   - t: The row for T.
    public init(s: SIMD3<Double>, t: SIMD3<Double>) {
        self.s = s
        self.t = t
    }
}
