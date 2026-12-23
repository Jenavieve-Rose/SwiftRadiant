// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: FindSkyBrushes, SunToPoint and SunToPlane, id's q3map/light.c
import RadiantBSP
import RadiantFoundation
import RadiantMap

/// The sun: light from one direction that reaches points which can see a sky brush.
struct LightSun: Sendable {
    /// The unit direction toward the sun (`sunDirection`).
    var direction: Vector3

    /// The sun's light, in lightmap units (`sunLight`).
    var light: Vector3

    /// The bounds of each brush with a sky side, grown by ``skyMargin``, assuming axial brushes (`skyBrushes`).
    var skyBounds: [(mins: Vector3, maxs: Vector3)]

    /// Creates the sun the world entity describes.
    ///
    /// Ritual's maps give `sundirection` as pitch, yaw and roll toward the sun and `suncolor` in lightmap
    /// units; without them there is no sun, as id's sky shaders without `q3map_sun` give none.
    ///
    /// - Parameters:
    ///   - world: The world entity.
    ///   - skyBounds: The bounds of the sky brushes.
    init(world: MapEntity, skyBounds: [(mins: Vector3, maxs: Vector3)]) {
        direction = LightMath.forward(world.lightVector("sundirection"))
        light = world.lightVector("suncolor")
        self.skyBounds = light == .zero ? [] : skyBounds
    }

    /// How far the sun is traced from a point: twice `MAX_WORLD_COORD`.
    static let traceLength: Float = 128 * 1024 * 2

    /// How far outside a sky brush a hit still counts as the sky.
    ///
    /// Id's margin is 1 unit. Relighting retail's homes2evil shows Ritual's is smaller: hits 0.1 outside a sky
    /// brush let the sun through and hits 0.152 outside don't. The value is one between the two.
    static let skyMargin: Float = 0.125

    /// Returns the bounds of every brush with a sky side (`FindSkyBrushes`).
    ///
    /// Id's code takes a brush's first six sides as its axial bounds, in −x, +x, −y, +y, −z, +z order.
    ///
    /// - Parameter input: The map.
    /// - Returns: The bounds.
    static func skyBounds(_ input: LightInput) -> [(mins: Vector3, maxs: Vector3)] {
        input.brushes.compactMap { brush in
            let sides = input.brushSides[brush.firstSide..<(brush.firstSide + brush.sideCount)]
            guard brush.sideCount >= 6,
                sides.contains(where: { input.shaders[$0.shader].surfaceFlags.contains(.sky) })
            else { return nil }
            func distance(_ side: Int) -> Float {
                input.planes[input.brushSides[brush.firstSide + side].plane].distance
            }
            return (
                Vector3(-distance(0) - skyMargin, -distance(2) - skyMargin, -distance(4) - skyMargin),
                Vector3(distance(1) + skyMargin, distance(3) + skyMargin, distance(5) + skyMargin)
            )
        }
    }

    /// Returns the sunlight that reaches a point (`SunToPoint`).
    ///
    /// A trace toward the sun must first hit a surface inside a sky brush; a second trace to that point
    /// collects the filters of translucent surfaces on the way.
    ///
    /// - Parameters:
    ///   - origin: The point.
    ///   - tracer: The world's tracer.
    ///   - scratch: The worker's scratch space.
    /// - Returns: The light, or zero.
    func light(at origin: Vector3, tracer: LightTracer, scratch: inout LightTraceScratch) -> Vector3 {
        if skyBounds.isEmpty { return .zero }
        let end = GeometryMath.multiplyAdd(origin, Double(Self.traceLength), direction)
        var trace = tracer.trace(origin, end, testAll: true, scratch: &scratch)
        let hit = trace.hit
        for bounds in skyBounds {
            if hit.x < bounds.mins.x || hit.x > bounds.maxs.x || hit.y < bounds.mins.y || hit.y > bounds.maxs.y
                || hit.z < bounds.mins.z || hit.z > bounds.maxs.z
            {
                continue
            }
            trace = tracer.trace(origin, hit, testAll: true, scratch: &scratch)
            return trace.filter * light
        }
        return .zero
    }

    /// Adds the sunlight that falls on a surface facing a direction (`SunToPlane`).
    ///
    /// - Parameters:
    ///   - origin: The point.
    ///   - normal: The surface's unit normal.
    ///   - color: The light so far, increased.
    ///   - tracer: The world's tracer.
    ///   - scratch: The worker's scratch space.
    func addLight(
        at origin: Vector3, normal: Vector3, to color: inout Vector3, tracer: LightTracer,
        scratch: inout LightTraceScratch
    ) {
        if skyBounds.isEmpty { return }
        let angle = Float(GeometryMath.wideDot(normal, direction))
        if angle <= 0 { return }
        color = GeometryMath.multiplyAdd(
            color, Double(angle), light(at: origin, tracer: tracer, scratch: &scratch))
    }
}
