// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: entity_t, parseMesh_t, ValueForKey, SetKeyValue and GetVectorForKey, id's q3map/qbsp.h and
// common/bspfile.c
import RadiantMap

/// A patch as the map gives it, before it becomes a draw surface (`parseMesh_t`).
struct MapPatchSurface: Sendable {
    /// The control points.
    var mesh: Mesh

    /// The shader in the compile's ``ShaderTable``.
    var shader: Int

    /// Whether lightmap grouping has taken it (`grouped`).
    var isGrouped = false
}

/// An entity of the compile (`entity_t`).
///
/// Its lists keep q3map's order: q3map puts each new brush, patch and key at the head of a linked list, so
/// the first in the file comes last.
struct GeometryEntity: Sendable {
    /// The entity's place in the map's file, for messages; the numbers of a compile leave groups out.
    var sourceIndex = 0

    /// The keys and values, the last in the file first (`epairs`).
    var pairs: [MapKeyValue] = []

    /// The brushes, the last in the file first.
    var brushes: [Brush] = []

    /// The patches, the last in the file first.
    var patches: [MapPatchSurface] = []

    /// The `origin` key's value (`origin`).
    var origin = Vec3.zero

    /// The first of the entity's draw surfaces in the compile's list (`firstDrawSurf`).
    var firstDrawSurface = 0

    /// The value of the first pair with the key, or `""` (`ValueForKey`).
    ///
    /// - Parameter key: The key, case-sensitive.
    /// - Returns: The value.
    func value(forKey key: String) -> String {
        pairs.first { $0.key == key }?.value ?? ""
    }

    /// Replaces the first pair with the key, or puts a new one first (`SetKeyValue`).
    ///
    /// - Parameters:
    ///   - value: The value.
    ///   - key: The key.
    mutating func setValue(_ value: String, forKey key: String) {
        if let index = pairs.firstIndex(where: { $0.key == key }) {
            pairs[index].value = value
        } else {
            pairs.insert(MapKeyValue(key: key, value: value), at: 0)
        }
    }

    /// The key's value read as three numbers, zero for those missing (`GetVectorForKey`).
    ///
    /// - Parameter key: The key.
    /// - Returns: The vector.
    func vector(forKey key: String) -> Vec3 {
        let numbers = value(forKey: key).split(whereSeparator: \.isWhitespace).prefix(3).map {
            Float(Double($0) ?? 0)
        }
        var vector = Vec3.zero
        for (axis, number) in numbers.enumerated() { vector[axis] = number }
        return vector
    }
}
