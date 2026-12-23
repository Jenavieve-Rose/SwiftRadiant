// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Select_ApplyMatrix, id's q3radiant/SELECT.CPP; Brush_MoveVertex's checks and Brush_SplitBrushByFace, id's
// q3radiant/Brush.cpp and CSG.CPP
public import RadiantMap

/// The numbers of a face, without its texture's name.
struct BrushWall: Sendable {
    /// Three points of the wall's plane.
    var points: MapPlanePoints

    /// Where the texture is.
    var projection: MapFaceProjection

    /// Returns the walls of a brush.
    ///
    /// - Parameter brush: The brush.
    /// - Returns: A wall for each face.
    static func walls(of brush: MapDocument.Brush) -> [BrushWall] {
        brush.faces.indices.map { BrushWall(points: brush.faces[$0].points, projection: brush.faces[$0].projection) }
    }
}

/// A change to a brush that has been worked out but not made.
public struct BrushChange: Sendable {
    /// The new walls, one for each face the brush had.
    var walls: [BrushWall]

    /// The positions of the faces that are left out.
    var dropped: Set<Int> = []

    /// The walls that stay.
    var used: [BrushWall] {
        dropped.isEmpty ? walls : walls.indices.filter { !dropped.contains($0) }.map { walls[$0] }
    }
}
