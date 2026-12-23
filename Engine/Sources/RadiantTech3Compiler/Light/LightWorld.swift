// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: PointToPolygonFormFactor, LightingAtSample and LightContributionToPoint, id's q3map/light.c
import Foundation
import RadiantFoundation

/// Everything needed to light a point: the tracer, the lights, the ambient colour and the sun.
///
/// It is immutable and shared by every worker; each worker brings its own ``LightTraceScratch``.
struct LightWorld: Sendable {
    /// The shadow tracer.
    let tracer: LightTracer

    /// The lights, in the order id's linked list holds them: the last created first.
    let lights: [LightSource]

    /// The light every sample starts with (`ambientColor`).
    let ambient: Vector3

    /// The sun.
    let sun: LightSun

    /// Whether form factors divide by 2π rather than id's mistyped constant (``LightOptions/exactFormFactorPi``).
    var exactFormFactorPi = false

    /// Whether a near point light shines as from 16 units (``LightOptions/limitsNearLights``).
    var limitsNearLights = false

    /// Returns how much of the hemisphere above a point a polygon covers, weighted by a normal
    /// (`PointToPolygonFormFactor`).
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - normal: The unit normal to weight by.
    ///   - winding: The polygon.
    ///   - exactPi: Whether to divide by 2π instead of id's `2 * 3.141592657`.
    /// - Returns: A fraction from 0 to 1, or 0 for a degenerate result.
    static func formFactor(
        _ point: Vector3, _ normal: Vector3, _ winding: [Vector3], exactPi: Bool = false
    ) -> Float {
        var directions = winding.map { LightMath.normalized($0 - point) }
        guard let first = directions.first else { return 0 }
        directions.append(first)
        var total = 0.0
        for i in winding.indices {
            let dot = min(max(Double(Float(GeometryMath.wideDot(directions[i], directions[i + 1]))), -1), 1)
            let angle = acos(dot)
            var triangleNormal = GeometryMath.cross(directions[i], directions[i + 1])
            if Double(LightMath.normalize(&triangleNormal)) < 0.0001 { continue }
            total = Double(Float(total + Double(Float(GeometryMath.wideDot(normal, triangleNormal))) * angle))
            if total > 6.3 || total < -6.3 { return 0 }
        }
        return Float(total / (2 * (exactPi ? Double.pi : 3.141592657)))
    }

    /// Returns the light that falls on a point of a surface (`LightingAtSample`).
    ///
    /// - Parameters:
    ///   - origin: The point.
    ///   - normal: The surface's unit normal there.
    ///   - testOcclusion: Whether lights and sun are traced for shadows.
    ///   - forceSunLight: Whether the sun is added even without shadow tests.
    ///   - scratch: The worker's scratch space.
    /// - Returns: The light, in lightmap units.
    func lighting(
        at origin: Vector3, normal: Vector3, testOcclusion: Bool, forceSunLight: Bool,
        scratch: inout LightTraceScratch
    ) -> Vector3 {
        var color = ambient
        for light in lights {
            if GeometryMath.wideDot(light.origin, normal) - GeometryMath.wideDot(normal, origin) < 0 { continue }
            if light.kind == .area {
                addAreaLight(light, origin, normal, testOcclusion, &color, &scratch)
                continue
            }
            guard let add = amount(of: light, at: origin, normal: normal), add > 1 else { continue }
            var filter = Vector3(1, 1, 1)
            if testOcclusion {
                let trace = tracer.trace(origin, light.origin, testAll: false, scratch: &scratch)
                if trace.passSolid { continue }
                filter = trace.filter
            }
            color = Self.adding(add, light.color, filter, to: color)
        }
        if testOcclusion || forceSunLight {
            sun.addLight(at: origin, normal: normal, to: &color, tracer: tracer, scratch: &scratch)
        }
        return color
    }

    /// Adds a light's colour to a sample, each channel worked in `double`.
    ///
    /// - Parameters:
    ///   - amount: The amount of the colour.
    ///   - light: The colour.
    ///   - filter: The part of each channel that gets through.
    ///   - color: The light so far.
    /// - Returns: The sum.
    private static func adding(_ amount: Double, _ light: Vector3, _ filter: Vector3, to color: Vector3) -> Vector3 {
        Vector3(
            Float(Double(color.x) + amount * Double(light.x) * Double(filter.x)),
            Float(Double(color.y) + amount * Double(light.y) * Double(filter.y)),
            Float(Double(color.z) + amount * Double(light.z) * Double(filter.z)))
    }

    /// Returns how much a point or spot light adds to a surface point before shadows, or `nil` when the
    /// point is outside a spotlight's cone.
    ///
    /// Id's code takes every distance under 16 units as 16. Ritual's does so only for spotlights: a point light
    /// closer than that keeps growing brighter, as test maps built with the original tool show,
    /// unless ``limitsNearLights`` is on.
    ///
    /// - Parameters:
    ///   - light: The light.
    ///   - origin: The point.
    ///   - normal: The surface's unit normal.
    /// - Returns: The amount.
    private func amount(of light: LightSource, at origin: Vector3, normal: Vector3) -> Double? {
        var direction = light.origin - origin
        var coneScale = 1.0
        if light.kind == .spotlight {
            let distanceByNormal = Double(Float(-GeometryMath.wideDot(direction, light.normal)))
            if distanceByNormal < 0 { return nil }
            let pointAtDistance = GeometryMath.multiplyAdd(light.origin, distanceByNormal, light.normal)
            let radiusAtDistance = Double(Float(Double(light.radiusByDistance) * distanceByNormal))
            let sampleRadius = Double(Float(LightMath.wideLength(origin - pointAtDistance)))
            if sampleRadius >= radiusAtDistance { return nil }
            if sampleRadius > radiusAtDistance - 32 {
                coneScale = Double(Float((radiusAtDistance - sampleRadius) / 32))
            }
        }
        let length = Double(LightMath.normalize(&direction))
        let distance = light.kind == .spotlight || limitsNearLights ? max(length, 16) : length
        let angle = GeometryMath.wideDot(normal, direction)
        if light.linear && light.kind == .point {
            return max(Double(Float(angle * light.photons * Double(LightScale.linear) - distance)), 0)
        }
        return Double(Float(light.photons / (distance * distance) * angle * coneScale))
    }

    /// Adds an area light's exact contribution to a surface point (the `exactPointToPolygon` part of
    /// `LightingAtSample`).
    ///
    /// - Parameters:
    ///   - light: The area light.
    ///   - origin: The point.
    ///   - normal: The surface's unit normal.
    ///   - testOcclusion: Whether to trace for shadows.
    ///   - color: The light so far, increased.
    ///   - scratch: The worker's scratch space.
    private func addAreaLight(
        _ light: LightSource, _ origin: Vector3, _ normal: Vector3, _ testOcclusion: Bool, _ color: inout Vector3,
        _ scratch: inout LightTraceScratch
    ) {
        let d = Double(Float(GeometryMath.wideDot(origin, light.normal) - Double(light.distance)))
        if !light.twoSided && d < -1 { return }
        var filter = Vector3(1, 1, 1)
        if testOcclusion {
            let trace = tracer.trace(origin, light.origin, testAll: false, scratch: &scratch)
            if trace.passSolid { return }
            filter = trace.filter
        }
        let pushed = d > -8 && d < 8 ? GeometryMath.multiplyAdd(origin, 8 - d, light.normal) : origin
        var factor = Self.formFactor(pushed, normal, light.winding, exactPi: exactFormFactorPi)
        if factor <= 0 {
            if !light.twoSided { return }
            factor = -factor
        }
        color = Self.adding(Double(factor), light.emitColor, filter, to: color)
    }
}
