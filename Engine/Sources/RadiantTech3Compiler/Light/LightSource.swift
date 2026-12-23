// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: light_t and CreateEntityLights, id's q3map/light.h and q3map/light.c
import RadiantFoundation

/// A light that shines on the map (`light_t`, `q3map/light.h`).
struct LightSource: Equatable, Sendable {
    /// What kind of light it is (`emittype_t`).
    enum Kind: Equatable, Sendable {
        /// A point that shines every way (`emit_point`).
        case point

        /// A polygon of a light-emitting surface (`emit_area`).
        case area

        /// A point that shines in a cone (`emit_spotlight`).
        case spotlight
    }

    /// The kind.
    var kind: Kind

    /// Where the light is; an area light's centre, pushed a unit off its surface.
    var origin: Vector3

    /// A spotlight's direction, or an area light's facing.
    var normal = Vector3.zero

    /// An area light's plane distance along its normal.
    var distance: Float = 0

    /// Whether the light falls off linearly instead of with the square of distance (`linearLight`).
    var linear = false

    /// The light's strength (`photons`), an integer in id's code.
    var photons: Double

    /// The light's colour, scaled so its largest component is 1.
    var color: Vector3

    /// A spotlight's cone radius per unit of distance (`radiusByDist`).
    var radiusByDistance: Float = 0

    /// Whether an area light shines from both sides (`twosided`), as fog's do.
    var twoSided = false

    /// An area light's polygon (`w`).
    var winding: [Vector3] = []

    /// An area light's colour times its value, before area is counted (`emitColor`).
    var emitColor = Vector3.zero

    /// The index of the entity the light came from, or `nil` for surface lights.
    var entity: Int?

    /// Whether a point light reaches entities through the light grid (spawn flag 2, `NO_ENTITIES`, unset).
    var lightsEntities = true

    /// Whether the game traces to an entity before lighting it with this light (spawn flag 4,
    /// `ENTITY_TRACE`).
    var entityTrace = false

    /// The value of the light's `light` key, which the game's sphere lights keep.
    var value: Float = 0

    /// The spotlight's cone radius per unit of distance the game's sphere lights keep.
    var sphereRadiusByDistance: Float = 0
}

/// The constants id's light stage scales lights by.
enum LightScale {
    /// The scale of all area lights (`areaScale`).
    static let area: Float = 0.25

    /// The scale of all point lights (`pointScale`).
    static let point: Float = 7500

    /// The scale of an area light's emitted colour (`formFactorValueScale`).
    static let formFactorValue: Float = 3

    /// The scale of linear lights (`linearScale`): 1 / 8000.
    static let linear = Float(1.0 / 8000)

    /// Returns a light value as `int` photons, the conversion id's code makes on assignment.
    ///
    /// - Parameter value: The value.
    /// - Returns: The value truncated toward zero, as a float.
    static func photons(_ value: Double) -> Double {
        guard value.isFinite, abs(value) < 2_147_483_648 else { return 0 }
        return Double(Int32(value))
    }
}
