// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantMap

/// The materials of a scene by the names of their textures.
struct MaterialNames: Sendable {
    /// The material that shows an object's own colour.
    static let colorMaterial: UInt32 = 0

    /// The number of materials that belong to no texture.
    static let reservedCount = 1

    /// Each texture's material.
    private var positions: [String: UInt32] = [:]

    /// The names in the order of their materials.
    private(set) var names: [String] = []

    /// The number of materials, with the reserved one.
    var count: Int { names.count + Self.reservedCount }

    /// Returns a texture's material, making one for a new name.
    ///
    /// - Parameter name: The name as a face gives it. Case and the kind of slash make no difference.
    /// - Returns: The material.
    mutating func insert(_ name: String) -> UInt32 {
        if let known = positions[name] { return known }
        let plain = name.lowercased().replacing("\\", with: "/")
        let material: UInt32
        if let known = positions[plain] {
            material = known
        } else {
            material = UInt32(count)
            names.append(plain)
            positions[plain] = material
        }
        // Remember the spelling too, so that the next face with it is quick.
        positions[name] = material
        return material
    }

    /// Returns a known texture's material.
    ///
    /// - Parameter name: The name.
    /// - Returns: The material, or the one for colours when the name is new.
    subscript(name: String) -> UInt32 { positions[name] ?? Self.colorMaterial }
}

/// How a texture lets see through it.
public enum MaterialKind: Equatable, Sendable {
    /// Not at all.
    case solid

    /// Through the holes in its picture.
    case cutOut

    /// As much as the picture and the texture's opacity say.
    case blended

    /// As ``blended``, on something that only helps to build, such as a trigger, which views can leave out.
    case helper
}

/// Triangles that can be seen through, which are drawn from back to front.
struct SeeThroughPart: Sendable {
    /// The object's slot.
    let slot: Int

    /// The middle.
    let center: SIMD3<Float>

    /// Whether views can leave it out.
    let isHelper: Bool

    /// The corners in the scene's vertex buffer, three for each triangle.
    let indices: [UInt32]
}

/// What changed in a scene, for the renderer to put on the GPU.
///
/// ``SceneBuilder`` makes it away from the main thread, and ``ViewportRenderer/apply(_:)`` takes it.
public struct SceneUpdate: Sendable {
    /// New corners.
    var vertices = BufferPatches<SceneVertex>()

    /// New triangles of solid faces.
    var solid = BufferPatches<UInt32>()

    /// New triangles of faces with holes.
    var cutOut = BufferPatches<UInt32>()

    /// New lines.
    var lines = BufferPatches<SceneLine>()

    /// The number of elements to draw of solid triangles, of those with holes, and of lines.
    var counts = SceneCounts()

    /// Every triangle that can be seen through.
    var seeThrough: [SeeThroughPart] = []

    /// The slot of each object, which is its place in ``ViewportRenderer/states``.
    public internal(set) var slots: [MapDocument.ObjectID: Int] = [:]

    /// The number of slots, used or not.
    public internal(set) var slotCount = 0

    /// The textures that weren't in the scene before, in the order of their materials.
    public internal(set) var newTextures: [String] = []

    /// The number of materials, with those of ``newTextures``.
    var materialCount = 0
}

/// How much of each buffer is drawn.
struct SceneCounts: Equatable, Sendable {
    /// The corners of solid triangles.
    var solid = 0

    /// The corners of triangles with holes.
    var cutOut = 0

    /// The lines.
    var lines = 0
}
