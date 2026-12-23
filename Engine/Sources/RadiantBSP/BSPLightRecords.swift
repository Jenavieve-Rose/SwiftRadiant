// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `BspSphereLight`, `BspLightDef` and `BspVisibility` in the reference's
// `engine/formats/include/fakk/bsp.h`
public import RadiantFoundation

/// A light the compiler kept for lighting entities (`mapspherel_t`).
public struct BSPSphereLight: Equatable, Sendable {
    /// The position.
    public var origin: Vector3
    /// The colour.
    public var color: Vector3
    /// The brightness.
    public var intensity: Float
    /// The leaf that holds it.
    public var leaf: Int
    /// Whether a trace must check that it reaches.
    public var needsTrace: Bool
    /// Whether it is a spot light.
    public var isSpotLight: Bool
    /// The spot light's direction.
    public var spotDirection: Vector3
    /// The spot light's radius for each unit of distance.
    public var spotRadiusByDistance: Float

    /// Creates a sphere light.
    ///
    /// - Parameters:
    ///   - origin: The position.
    ///   - color: The colour.
    ///   - intensity: The brightness.
    ///   - leaf: The leaf that holds it.
    ///   - needsTrace: Whether a trace must check that it reaches.
    ///   - isSpotLight: Whether it is a spot light.
    ///   - spotDirection: The spot light's direction.
    ///   - spotRadiusByDistance: The spot light's radius for each unit of distance.
    public init(
        origin: Vector3,
        color: Vector3,
        intensity: Float,
        leaf: Int,
        needsTrace: Bool,
        isSpotLight: Bool,
        spotDirection: Vector3,
        spotRadiusByDistance: Float
    ) {
        self.origin = origin
        self.color = color
        self.intensity = intensity
        self.leaf = leaf
        self.needsTrace = needsTrace
        self.isSpotLight = isSpotLight
        self.spotDirection = spotDirection
        self.spotRadiusByDistance = spotRadiusByDistance
    }
}

/// How a surface gives light (`dlightdef_t`).
public struct BSPLightDef: Equatable, Sendable {
    /// The light's intensity.
    public var intensity: Int
    /// The light's angle in degrees.
    public var angle: Int
    /// The lightmap's resolution.
    public var lightmapResolution: Int
    /// Whether both sides give light.
    public var twoSided: Bool
    /// Whether the light falls off linearly.
    public var linear: Bool
    /// The light's colour.
    public var color: Vector3
    /// How fast the light falls off.
    public var falloff: Float
    /// The fraction of the light that backsplashes.
    public var backsplashFraction: Float
    /// How far the backsplash reaches.
    public var backsplashDistance: Float
    /// The size the surface is divided into for lighting.
    public var subdivide: Float
    /// Whether it is an auto sprite.
    public var autosprite: Bool

    /// Creates a light definition.
    ///
    /// - Parameters:
    ///   - intensity: The light's intensity.
    ///   - angle: The light's angle in degrees.
    ///   - lightmapResolution: The lightmap's resolution.
    ///   - twoSided: Whether both sides give light.
    ///   - linear: Whether the light falls off linearly.
    ///   - color: The light's colour.
    ///   - falloff: How fast the light falls off.
    ///   - backsplashFraction: The fraction of the light that backsplashes.
    ///   - backsplashDistance: How far the backsplash reaches.
    ///   - subdivide: The size the surface is divided into for lighting.
    ///   - autosprite: Whether it is an auto sprite.
    public init(
        intensity: Int,
        angle: Int,
        lightmapResolution: Int,
        twoSided: Bool,
        linear: Bool,
        color: Vector3,
        falloff: Float,
        backsplashFraction: Float,
        backsplashDistance: Float,
        subdivide: Float,
        autosprite: Bool
    ) {
        self.intensity = intensity
        self.angle = angle
        self.lightmapResolution = lightmapResolution
        self.twoSided = twoSided
        self.linear = linear
        self.color = color
        self.falloff = falloff
        self.backsplashFraction = backsplashFraction
        self.backsplashDistance = backsplashDistance
        self.subdivide = subdivide
        self.autosprite = autosprite
    }
}

/// Which clusters see which (`visibility`).
public struct BSPVisibility: Equatable, Sendable {
    /// The number of clusters; zero when the map has no visibility lump.
    public var clusterCount: Int
    /// The bytes in each cluster's row.
    public var clusterBytes: Int
    /// The rows, `clusterCount` of `clusterBytes` each.
    public var bits: [UInt8]

    /// Creates a visibility.
    ///
    /// - Parameters:
    ///   - clusterCount: The number of clusters; zero when the map has no visibility lump.
    ///   - clusterBytes: The bytes in each cluster's row.
    ///   - bits: The rows, `clusterCount` of `clusterBytes` each.
    public init(
        clusterCount: Int,
        clusterBytes: Int,
        bits: [UInt8]
    ) {
        self.clusterCount = clusterCount
        self.clusterBytes = clusterBytes
        self.bits = bits
    }

    /// No clusters.
    public static let empty = BSPVisibility(clusterCount: 0, clusterBytes: 0, bits: [])
}
