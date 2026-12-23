// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: side_t and MAX_BUILD_SIDES, id's q3map/qbsp.h, and ParseRawBrush, id's q3map/map.c

/// A brush as the map file gives it: one side per plane, in file order (`ParseRawBrush`, `q3map/map.c`).
///
/// The sides are not yet planes: duplicate, mirrored and degenerate sides are dropped later, when the
/// compile turns the points into planes (C.2).
public struct MapBrush: Hashable, Sendable {
    /// The largest number of sides a brush may have (`MAX_BUILD_SIDES`, `q3map/qbsp.h`).
    public static let maximumSideCount = 300

    /// The brush's sides in file order.
    public var sides: [MapBrushSide]

    /// Creates a brush.
    ///
    /// - Parameter sides: The sides in file order.
    public init(sides: [MapBrushSide]) {
        self.sides = sides
    }
}

/// One side of a brush: three points on its plane and how its texture lies (`side_t` before planes).
///
/// The line is id's old brush format, `( x y z ) ( x y z ) ( x y z ) texture shiftS shiftT rotation scaleS
/// scaleT`, then three numbers that Q3Radiant and Ritual's editor always write, then Ritual's settings for
/// the face (``MapSurfaceSetting``).
public struct MapBrushSide: Hashable, Sendable {
    /// The three points, in order, whose plane the side lies on; the normal points out of the brush.
    public var points: [MapPoint]

    /// The texture's name under `textures/`, as the editor wrote it.
    public var texture: String

    /// How the texture is placed on the side.
    public var projection: MapTextureProjection

    /// The contents, surface flags and value written after the texture, or `nil` when the line ends there.
    public var flags: MapSurfaceFlags?

    /// Ritual's settings for this face, in the order written.
    public var settings: [MapSurfaceSetting]

    /// Creates a side.
    ///
    /// - Parameters:
    ///   - points: Three points on the side's plane.
    ///   - texture: The texture's name under `textures/`.
    ///   - projection: How the texture is placed.
    ///   - flags: The contents, surface flags and value, if the line has them.
    ///   - settings: Ritual's settings for the face.
    public init(
        points: [MapPoint], texture: String, projection: MapTextureProjection, flags: MapSurfaceFlags?,
        settings: [MapSurfaceSetting]
    ) {
        self.points = points
        self.texture = texture
        self.projection = projection
        self.flags = flags
        self.settings = settings
    }
}

/// A point of a map, in double precision as the file's text gives it.
public typealias MapPoint = SIMD3<Double>

/// How a texture lies on a brush side in id's old brush format.
///
/// The numbers are kept as written; id's compiler reads the shifts and rotation as integers (`atoi`) and the
/// scales as `atof` (`ParseRawBrush`), which the compile applies (C.2).
public struct MapTextureProjection: Hashable, Sendable {
    /// The texture's shift along S and T, in texels.
    public var shift: SIMD2<Double>

    /// The texture's rotation in degrees.
    public var rotation: Double

    /// The texture's scale along S and T.
    public var scale: SIMD2<Double>

    /// Creates a projection.
    ///
    /// - Parameters:
    ///   - shift: The shift along S and T.
    ///   - rotation: The rotation in degrees.
    ///   - scale: The scale along S and T.
    public init(shift: SIMD2<Double>, rotation: Double, scale: SIMD2<Double>) {
        self.shift = shift
        self.rotation = rotation
        self.scale = scale
    }
}

/// The contents, surface flags and value an editor writes on a face or a patch.
///
/// id's compiler keeps only the detail bit of the contents and takes the rest from the shader (`ParseRawBrush`);
/// Ritual's editor writes its own bits here too (`surfaceflags.h`).
public struct MapSurfaceFlags: Hashable, Sendable {
    /// The contents bits.
    public var contents: Int32

    /// The surface flag bits.
    public var surfaceFlags: Int32

    /// The value, which id's compiler ignores.
    public var value: Int32

    /// Creates the three numbers.
    ///
    /// - Parameters:
    ///   - contents: The contents bits.
    ///   - surfaceFlags: The surface flag bits.
    ///   - value: The value.
    public init(contents: Int32, surfaceFlags: Int32, value: Int32) {
        self.contents = contents
        self.surfaceFlags = surfaceFlags
        self.value = value
    }
}
