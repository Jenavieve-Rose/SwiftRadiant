// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantMap

/// A face of a brush in a map.
public struct MapFaceID: Hashable, Sendable {
    /// The brush.
    public let brush: MapDocument.ObjectID

    /// The face's position in it.
    public let index: Int

    /// Names a face.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - index: The face's position in it.
    public init(brush: MapDocument.ObjectID, index: Int) {
        self.brush = brush
        self.index = index
    }
}

extension MapDocument {
    /// Returns those of some identifiers whose objects are in the map and can be selected.
    ///
    /// - Parameter ids: The identifiers.
    /// - Returns: The ones in the map, without those in hidden and locked layers.
    func selectable(_ ids: Set<ObjectID>) -> Set<ObjectID> {
        guard !ids.isEmpty else { return [] }
        var found: Set<ObjectID> = []
        for entity in entities {
            if ids.contains(entity.id) { found.insert(entity.id) }
            for primitive in entity.primitives where ids.contains(primitive.id) { found.insert(primitive.id) }
            if found.count == ids.count { break }
        }
        return found.subtracting(untouchableObjects)
    }

    /// Returns those of some faces that are in the map and can be selected.
    ///
    /// - Parameter faces: The faces.
    /// - Returns: The ones in the map, without those in hidden and locked layers.
    func selectable(_ faces: Set<MapFaceID>) -> Set<MapFaceID> {
        guard !faces.isEmpty else { return [] }
        let brushes = selectable(Set(faces.map(\.brush)))
        var counts: [ObjectID: Int] = [:]
        for entity in entities {
            for case .brush(let brush) in entity.primitives where brushes.contains(brush.id) {
                counts[brush.id] = brush.faces.count
            }
            if counts.count == brushes.count { break }
        }
        return faces.filter { $0.index >= 0 && $0.index < counts[$0.brush, default: 0] }
    }
}
