// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CreateSurfaceLights and SubdivideAreaLight, id's q3map/light.c
import RadiantBSP
import RadiantFoundation

extension LightSource {
    /// How large a light-emitting polygon may be along an axis before it is split, when its shader says
    /// nothing (`defaultLightSubdivide`).
    static let defaultSubdivide: Float = 999

    /// Creates the lights of every surface whose light settings give it a light value
    /// (`CreateSurfaceLights`).
    ///
    /// Ritual's maps carry each surface's light value, colour and other settings in the light definitions
    /// lump, one per surface, which stand in for id's shader info here.
    ///
    /// - Parameters:
    ///   - input: The map.
    ///   - tests: The surfaces' shadow tests; a surface with one emits from its facets.
    /// - Returns: The lights, in surface order; a polygon's backsplash light follows it.
    static func surfaceLights(_ input: LightInput, tests: [LightSurfaceTest?]) -> [LightSource] {
        var lights: [LightSource] = []
        for (index, surface) in input.surfaces.enumerated() where index < input.lightDefs.count {
            let definition = input.lightDefs[index]
            if definition.intensity == 0 { continue }
            let subdivide = definition.subdivide != 0 ? definition.subdivide : defaultSubdivide
            let twoSided = input.shaders[surface.shader].contentFlags.contains(.fog)
            let emitter = Emitter(definition: definition, twoSided: twoSided, subdivide: subdivide)
            if definition.autosprite {
                if let light = spriteLight(surface, input, tests[index], definition) { lights.append(light) }
                continue
            }
            for side in 0...(definition.twoSided ? 1 : 0) {
                for (winding, normal) in polygons(surface, input, tests[index]) {
                    let points = side == 1 ? LightWinding.reversed(winding) : winding
                    emitter.subdivide(points, normal: side == 1 ? -normal : normal, backsplash: true, into: &lights)
                }
            }
        }
        return lights
    }

    /// Returns the polygons a surface emits light from, with their normals: its facets when it has a shadow
    /// test, else its vertices as one polygon facing the surface's normal.
    ///
    /// - Parameters:
    ///   - surface: The surface.
    ///   - input: The map.
    ///   - test: The surface's shadow test, if any.
    /// - Returns: The polygons and normals.
    private static func polygons(
        _ surface: BSPSurface, _ input: LightInput, _ test: LightSurfaceTest?
    ) -> [([Vector3], Vector3)] {
        if let test {
            return test.facets.map { ($0.points, Vector3($0.surface.x, $0.surface.y, $0.surface.z)) }
        }
        let points = input.drawVerts[surface.firstVertex..<(surface.firstVertex + surface.vertexCount)]
        return [(points.map(\.position), surface.lightmapNormal)]
    }

    /// Returns the point light an autosprite surface becomes, at the centre of its quad.
    ///
    /// - Parameters:
    ///   - surface: The surface.
    ///   - input: The map.
    ///   - test: The surface's shadow test, if any.
    ///   - definition: The surface's light settings.
    /// - Returns: The light, or `nil` for a surface without four vertices.
    private static func spriteLight(
        _ surface: BSPSurface, _ input: LightInput, _ test: LightSurfaceTest?, _ definition: BSPLightDef
    ) -> LightSource? {
        let corners: [Vector3]
        if let facet = test?.facets.first, facet.points.count == 4 {
            corners = facet.points
        } else if test == nil && surface.vertexCount == 4 {
            corners = (0..<4).map { input.drawVerts[surface.firstVertex + $0].position }
        } else {
            return nil
        }
        let origin = (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
        return LightSource(
            kind: .point, origin: origin,
            photons: LightScale.photons(Double(definition.intensity) * Double(LightScale.point)),
            color: definition.color)
    }
}

/// A light-emitting surface's settings while its polygons become area lights.
private struct Emitter {
    /// The surface's light settings.
    let definition: BSPLightDef

    /// Whether the lights shine from both sides, as fog's do.
    let twoSided: Bool

    /// The largest size along an axis before a polygon is split.
    let subdivide: Float

    /// Adds the area lights of a polygon, splitting it in half along any axis longer than the limit
    /// (`SubdivideAreaLight`).
    ///
    /// A polygon that was split never gets a backsplash light.
    ///
    /// - Parameters:
    ///   - points: The polygon.
    ///   - normal: The direction it shines.
    ///   - backsplash: Whether to add a backsplash point light.
    ///   - lights: The lights, extended.
    func subdivide(_ points: [Vector3], normal: Vector3, backsplash: Bool, into lights: inout [LightSource]) {
        let (mins, maxs) = LightWinding.bounds(points)
        for axis in 0..<3 where maxs[axis] - mins[axis] > subdivide {
            var planeNormal = Vector3.zero
            planeNormal[axis] = 1
            let (front, back) = LightWinding.clip(
                points, normal: planeNormal, distance: (maxs[axis] + mins[axis]) * 0.5, epsilon: 0.1)
            if let front { self.subdivide(front, normal: normal, backsplash: false, into: &lights) }
            if let back { self.subdivide(back, normal: normal, backsplash: false, into: &lights) }
            return
        }
        let area = LightWinding.area(points)
        if area <= 0 || area > 20_000_000 { return }
        let value = Float(definition.intensity)
        let center = LightWinding.center(points)
        var light = LightSource(
            kind: .area, origin: center + normal,
            photons: LightScale.photons(Double(Float(Double(value) * Double(area) * 0.25))),
            color: definition.color)
        light.normal = normal
        light.distance = GeometryMath.dot(center, normal)
        light.winding = points
        light.emitColor = GeometryMath.multiplyAdd(.zero, Double(value) * 0.75, definition.color)
        light.twoSided = twoSided
        lights.append(light)
        if backsplash && definition.backsplashFraction > 0 {
            let splash = LightSource(
                kind: .point,
                origin: GeometryMath.multiplyAdd(light.origin, Double(definition.backsplashDistance), normal),
                photons: LightScale.photons(light.photons * Double(definition.backsplashFraction)),
                color: definition.color)
            lights.append(splash)
        }
    }
}
