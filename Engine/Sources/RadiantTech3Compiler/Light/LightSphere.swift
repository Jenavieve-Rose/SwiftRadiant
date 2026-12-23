// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Ritual's entity light lumps (LUMP_ENTLIGHTS, LUMP_ENTLIGHTSVIS), read by R_LoadSphereLights in the
// reference engine's renderer/tr_bsp.c; the rules are inferred from Ritual's compiled maps
import RadiantBSP
public import RadiantFoundation
import RadiantMap

/// A light the game keeps to light entities, as Ritual's entity light lump stores it (`BSPSphereLight`).
///
/// Light entities without spawn flag 2 come first, in entity order, then one light per light-emitting
/// surface, in surface order.
public struct LightSphere: Equatable, Sendable {
    /// Where the light is.
    public var origin: Vector3

    /// The colour as the entity gives it, not normalised; white when it gives none.
    public var color: Vector3

    /// The entity's `light` value, or a surface's value times its area over 30,000.
    public var intensity: Float

    /// The leaf the origin lies in.
    public var leaf: Int

    /// Whether the game traces to an entity before lighting it (spawn flag 4).
    public var needsTrace: Bool

    /// Whether the light shines in a cone.
    public var isSpotLight: Bool

    /// The cone's direction: the spotlight's aim, or a surface's normal.
    public var spotDirection: Vector3

    /// The cone's radius per unit of distance; for a surface, minus the polygon's mean radius.
    public var spotRadiusByDistance: Float

    /// Creates a sphere light.
    ///
    /// - Parameters:
    ///   - origin: Where the light is.
    ///   - color: The colour.
    ///   - intensity: The intensity.
    ///   - leaf: The leaf the origin lies in.
    ///   - needsTrace: Whether the game traces to entities.
    ///   - isSpotLight: Whether the light is a cone.
    ///   - spotDirection: The cone's direction.
    ///   - spotRadiusByDistance: The cone's radius per unit of distance.
    public init(
        origin: Vector3, color: Vector3, intensity: Float, leaf: Int, needsTrace: Bool, isSpotLight: Bool,
        spotDirection: Vector3, spotRadiusByDistance: Float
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

extension LightStage {
    /// The most sphere lights one leaf lists.
    static let maximumLightsPerLeaf = 60

    /// Returns a number written as text with six decimals (C's `%f`) and read back.
    ///
    /// Ritual's tool hands a spotlight's direction and spread on as text: every one in retail's lumps is a
    /// number of six decimals, and so are all 480 in a test map built with the original tool. The lightmaps are
    /// lit with the unrounded values. Zero loses its sign, and a tiny negative number becomes negative zero.
    ///
    /// - Parameter value: The number.
    /// - Returns: The number read back.
    static func printed(_ value: Float) -> Float {
        if value == 0 { return 0 }
        return Float((Double(value) * 1_000_000).rounded(.toNearestOrAwayFromZero) / 1_000_000)
    }

    /// Returns the game's sphere lights (the entity light lump).
    ///
    /// - Returns: The lights.
    func sphereLights() -> [LightSphere] {
        var spheres: [LightSphere] = []
        for light in createdLights where light.entity != nil && light.lightsEntities {
            let color = input.entities[light.entity ?? 0].lightSphereColor
            spheres.append(
                LightSphere(
                    origin: light.origin, color: color, intensity: light.value, leaf: pointLeaf(light.origin),
                    needsTrace: light.entityTrace, isSpotLight: light.kind == .spotlight,
                    spotDirection: light.kind == .spotlight
                        ? Vector3(
                            Self.printed(light.normal.x), Self.printed(light.normal.y), Self.printed(light.normal.z))
                        : .zero,
                    spotRadiusByDistance: Self.printed(light.sphereRadiusByDistance)))
        }
        for (index, surface) in input.surfaces.enumerated() where index < input.lightDefs.count {
            let definition = input.lightDefs[index]
            if definition.intensity == 0 { continue }
            let points = (0..<surface.vertexCount).map { input.drawVerts[surface.firstVertex + $0].position }
            if points.isEmpty { continue }
            let center = LightWinding.center(points)
            let normal = surface.lightmapNormal
            let area = LightWinding.area(points)
            var total = 0.0
            for point in points { total = Double(Float(total + LightMath.wideLength(point - center))) }
            let radius = Float(total / Double(points.count))
            let origin = center + normal
            spheres.append(
                LightSphere(
                    origin: origin, color: definition.color,
                    intensity: Float(definition.intensity) * area * LightScale.area / LightScale.point,
                    leaf: pointLeaf(origin), needsTrace: false, isSpotLight: true, spotDirection: normal,
                    spotRadiusByDistance: -radius))
        }
        return spheres
    }

    /// Returns the leaf a point lies in, taking the back side of a plane it lies on.
    ///
    /// The retail lumps fit a side test in double precision that sends points on a plane to the back
    /// (swamp1 and homes2evil: every sphere light's leaf matches; front-on-plane or single precision put
    /// 8 and 134, or 2, in the wrong leaf).
    ///
    /// - Parameter point: The point.
    /// - Returns: The leaf's index.
    func pointLeaf(_ point: Vector3) -> Int {
        var child = world.tracer.tree.root
        let nodes = world.tracer.tree.nodes
        while child >= 0 {
            let node = nodes[Int(child)]
            let height =
                Double(point.x) * Double(node.normal.x) + Double(point.y) * Double(node.normal.y)
                + Double(point.z) * Double(node.normal.z) - Double(node.distance)
            child = height <= 0 ? node.children[1] : node.children[0]
        }
        return Int(-1 - child)
    }

    /// Returns the lists of sphere lights each leaf sees (the entity light visibility lump).
    ///
    /// Each leaf in a cluster lists the lights in clusters it can see whose distance from the leaf's
    /// centre, less `sqrt(750 × intensity)`, is no more than the reach, nearest first (lights at equal
    /// distances in the order ``sortByDistance(_:)`` leaves them), at most ``maximumLightsPerLeaf``; every
    /// list ends with −1. Leaves outside every cluster list nothing.
    ///
    /// The reach is the largest half-diagonal of the bounds of the clustered leaves so far, this one
    /// included, so early leaves reach less far. Distances are sorted rounded to single precision. With
    /// these rules all 107,533 lists in Ritual's 30 retail BSPs come out the same, order included. A light
    /// of negative intensity has no real radius; every leaf that sees it lists it (fog and water).
    ///
    /// - Parameter spheres: The sphere lights.
    /// - Returns: The lump's bytes: little-endian 32-bit integers.
    func sphereLightVisibility(_ spheres: [LightSphere]) -> [UInt8] {
        var bytes: [UInt8] = []
        let clusters = spheres.map { input.leafs.indices.contains($0.leaf) ? input.leafs[$0.leaf].cluster : -1 }
        let radii = spheres.map { (750 * Double($0.intensity)).squareRoot() }
        var reach = 0.0
        for leaf in input.leafs {
            var listed: [(distance: Float, light: Int)] = []
            if leaf.cluster >= 0 {
                reach = max(reach, Self.length(SIMD3<Double>(leaf.maxs) - SIMD3<Double>(leaf.mins)) * 0.5)
                let center = (SIMD3<Double>(leaf.mins) + SIMD3<Double>(leaf.maxs)) * 0.5
                for (index, sphere) in spheres.enumerated() where isVisible(leaf.cluster, clusters[index]) {
                    let distance = Self.length(SIMD3<Double>(sphere.origin) - center)
                    // A negative intensity's NaN radius fails this test, so such a light is listed.
                    if distance - radii[index] > reach { continue }
                    listed.append((Float(distance), index))
                }
                Self.sortByDistance(&listed)
            }
            for entry in listed.prefix(Self.maximumLightsPerLeaf) { Self.append(Int32(entry.light), to: &bytes) }
            Self.append(-1, to: &bytes)
        }
        return bytes
    }

    /// Returns a vector's length, worked in double precision (id's `VectorLength` on x87); the sort rounds
    /// it to single precision.
    ///
    /// - Parameter vector: The vector.
    /// - Returns: The length.
    private static func length(_ vector: SIMD3<Double>) -> Double {
        (vector * vector).sum().squareRoot()
    }

    /// Returns whether one cluster can see another by the map's visibility.
    ///
    /// - Parameters:
    ///   - from: The seeing cluster.
    ///   - to: The seen cluster.
    /// - Returns: Whether it is visible; never for a cluster below 0.
    func isVisible(_ from: Int, _ to: Int) -> Bool {
        let visibility = input.visibility
        guard from >= 0, to >= 0 else { return false }
        if visibility.bits.isEmpty { return true }
        let offset = from * visibility.clusterBytes + (to >> 3)
        guard visibility.bits.indices.contains(offset) else { return false }
        return visibility.bits[offset] & (1 << UInt8(to & 7)) != 0
    }

    /// Appends a little-endian 32-bit integer.
    ///
    /// - Parameters:
    ///   - value: The integer.
    ///   - bytes: The bytes, extended.
    private static func append(_ value: Int32, to bytes: inout [UInt8]) {
        let bits = UInt32(bitPattern: value)
        bytes += [UInt8(bits & 0xff), UInt8((bits >> 8) & 0xff), UInt8((bits >> 16) & 0xff), UInt8(bits >> 24)]
    }
}

extension MapEntity {
    /// The colour a light entity's sphere light keeps: `_color` or `color` as written, else white.
    var lightSphereColor: Vector3 { LightSource.rawLightColor(self) ?? Vector3(1, 1, 1) }
}
