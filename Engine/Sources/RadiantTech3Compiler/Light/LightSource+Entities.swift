import Foundation
import RadiantFoundation
import RadiantMap

// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CreateEntityLights and FindTargetEntity, id's q3map/light.c; the light entity's keys in Ritual's
// QUAKED comment for `light`, fgame/light.cpp

extension LightSource {
    /// Spawn flag 1: the light falls off linearly (`LINEAR`).
    static let linearFlag = 1

    /// Spawn flag 2: the light lights only the world, not entities (`NO_ENTITIES`).
    static let noEntitiesFlag = 2

    /// Spawn flag 4: the game traces from an entity to the light before lighting it (`ENTITY_TRACE`).
    static let entityTraceFlag = 4

    /// The default `light` value of a light entity.
    static let defaultValue: Float = 300

    /// The default cone angle of a spotlight aimed with `angles`, in degrees (Ritual's `spot_angle`).
    static let defaultSpotAngle: Float = 45

    /// Creates the lights of every entity whose class name starts with `light` (`CreateEntityLights`).
    ///
    /// Besides id's keys (`light`, `_light`, `_color`, `target`, `radius`, spawn flag 1), Ritual's lights
    /// take `color`, and `angles` with `spot_angle` for a spotlight without a target. Spawn flags 2 and 4
    /// matter only to the game's sphere lights.
    ///
    /// - Parameter entities: The map's entities.
    /// - Returns: The lights, in entity order.
    static func entityLights(_ entities: [MapEntity]) -> [LightSource] {
        entities.indices.compactMap { index in
            let entity = entities[index]
            guard (entity.value(forKey: "classname") ?? "").hasPrefix("light") else { return nil }
            return entityLight(entity, index: index, entities: entities)
        }
    }

    /// Creates one entity's light.
    ///
    /// - Parameters:
    ///   - entity: The entity.
    ///   - index: Its index.
    ///   - entities: All entities, to find a target.
    /// - Returns: The light.
    private static func entityLight(_ entity: MapEntity, index: Int, entities: [MapEntity]) -> LightSource {
        let spawnFlags = Int(entity.lightFloat("spawnflags"))
        var value = entity.lightFloat("light")
        if value == 0 { value = entity.lightFloat("_light") }
        if value == 0 { value = defaultValue }
        var light = LightSource(
            kind: .point, origin: entity.lightVector("origin"),
            photons: LightScale.photons(Double(value) * Double(LightScale.point)),
            color: lightColor(entity))
        light.linear = spawnFlags & linearFlag != 0
        light.entity = index
        light.lightsEntities = spawnFlags & noEntitiesFlag == 0
        light.entityTrace = spawnFlags & entityTraceFlag != 0
        light.value = value
        if let target = entity.value(forKey: "target"), !target.isEmpty {
            aim(&light, at: target, radius: entity.lightFloat("radius"), entities: entities)
        } else if entity.hasLightKey("angles") {
            var angle = entity.lightDouble("spot_angle")
            if angle == 0 { angle = Double(defaultSpotAngle) }
            light.kind = .spotlight
            light.normal = LightMath.forward(entity.lightVector("angles"))
            light.radiusByDistance = Float(tan(angle * Double.pi / 180))
            light.sphereRadiusByDistance = light.radiusByDistance
        }
        return light
    }

    /// Returns a light entity's colour scaled so its largest component is 1, white when it has none.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: The colour.
    static func lightColor(_ entity: MapEntity) -> Vector3 {
        guard let color = rawLightColor(entity) else { return Vector3(1, 1, 1) }
        return LightMath.colorNormalized(color)
    }

    /// Returns the colour a light entity gives, `_color` or Ritual's `color`, as written.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: The colour, or `nil` when neither key is set.
    static func rawLightColor(_ entity: MapEntity) -> Vector3? {
        if entity.hasLightKey("_color") { return entity.lightVector("_color") }
        if entity.hasLightKey("color") { return entity.lightVector("color") }
        return nil
    }

    /// Makes a light a spotlight aimed at its target (`FindTargetEntity` and the spotlight part of
    /// `CreateEntityLights`).
    ///
    /// A missing target leaves the light a point light.
    ///
    /// - Parameters:
    ///   - light: The light, changed.
    ///   - target: The target's name.
    ///   - radius: The `radius` key; 0 means 64.
    ///   - entities: All entities.
    private static func aim(_ light: inout LightSource, at target: String, radius: Float, entities: [MapEntity]) {
        guard let aimed = entities.first(where: { ($0.value(forKey: "targetname") ?? "") == target }) else { return }
        var normal = aimed.lightVector("origin") - light.origin
        var distance = LightMath.normalize(&normal)
        let coneRadius = radius == 0 ? 64 : radius
        if distance == 0 { distance = 64 }
        light.normal = normal
        light.radiusByDistance = Float((Double(coneRadius) + 16) / Double(distance))
        light.sphereRadiusByDistance = light.radiusByDistance
        light.kind = .spotlight
    }
}
