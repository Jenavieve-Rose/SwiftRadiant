// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Select_SetTexture and FindReplaceTextures, id's q3radiant/SELECT.CPP; SetFaceTexdef, id's
// q3radiant/Brush.cpp
import RadiantGeometry
import RadiantMap

extension MapDocument {
    /// Returns a brush.
    ///
    /// - Parameter id: Its identifier.
    /// - Returns: The brush, or `nil` when the map has none.
    func brush(_ id: ObjectID) -> Brush? {
        for entity in entities {
            for case .brush(let brush) in entity.primitives where brush.id == id { return brush }
        }
        return nil
    }

    /// Returns the brushes and patches whose textures a command changes.
    ///
    /// - Parameters:
    ///   - objects: The selected objects.
    ///   - faces: The selected faces.
    /// - Returns: The positions of the faces for each brush, or `nil` for all.
    func surfaces(objects: Set<ObjectID>, faces: Set<MapFaceID>) -> [ObjectID: Set<Int>?] {
        var targets: [ObjectID: Set<Int>?] = [:]
        if !objects.isEmpty { for id in bodies(of: objects).primitives { targets.updateValue(nil, forKey: id) } }
        for (brush, group) in Dictionary(grouping: faces, by: \.brush) { targets[brush] = Set(group.map(\.index)) }
        return targets
    }

    /// Moves the wall of a face.
    ///
    /// - Parameters:
    ///   - face: The face.
    ///   - offset: How far.
    ///   - locksTextures: Whether its texture stays in place on it.
    /// - Returns: `false` when nothing of the brush would be left.
    /// - Throws: ``MapEditError`` for a brush that the map can't hold.
    mutating func move(
        _ face: MapFaceID, by offset: MapPoint, locksTextures: Bool
    ) throws(MapEditError) -> Bool {
        let dialect = dialect
        var isPossible = false
        try updatePrimitives([face.brush]) { primitive in
            guard case .brush(let brush) = primitive,
                let moved = brush.movingFaces(
                    [face.index], by: offset, dialect: dialect, locksTextures: locksTextures)
            else { return }
            primitive = .brush(moved)
            isPossible = true
        }
        return isPossible
    }
}
