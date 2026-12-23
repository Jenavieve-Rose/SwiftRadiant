// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Select_ApplyMatrix, id's q3radiant/SELECT.CPP; Brush_MoveVertex's checks and Brush_SplitBrushByFace, id's
// q3radiant/Brush.cpp and CSG.CPP
public import RadiantMap
import simd

extension MapDocument.Brush {
    /// Cuts the brush in two.
    ///
    /// - Parameters:
    ///   - points: Three points of the plane to cut along, in a map file's order.
    ///   - cap: A face whose texture, flags and settings the new wall gets, or `nil` for the brush's first.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The part in front of the plane and the part behind it. One is `nil`, and the other the whole brush,
    ///   when the plane doesn't cut it. For a brush whose sides can't be worked out there is no answer.
    public func cut(
        by points: MapPlanePoints, cap: MapDocument.Face? = nil, dialect: MapDialect
    ) -> (front: MapDocument.Brush?, back: MapDocument.Brush?)? {
        let shape = BrushShape(self, dialect: dialect)
        guard shape.problem == nil, let model = cap ?? faces.first,
            let plane = FacePlane(points, snaps: dialect.snapsPlanes)
        else { return nil }
        let heights = shape.faces.flatMap(\.corners).map(plane.height)
        guard heights.contains(where: { $0 > FacePlane.distanceEpsilon }) else { return (nil, self) }
        guard heights.contains(where: { $0 < -FacePlane.distanceEpsilon }) else { return (self, nil) }

        var wall = model
        wall.points = points
        guard let polygon = BrushShape(adding(wall), dialect: dialect).faces.last, polygon.index == faces.count
        else { return nil }
        if !points.isWhole {
            let better =
                dialect.hasWholePoints
                ? WallPoints.whole(near: polygon.corners, facing: plane.normal)
                : WallPoints.spread(over: polygon.corners, facing: plane.normal)?.map { $0.tidied() }
            wall.points = better ?? points
        }
        wall.projection = .plain(like: model.projection, facing: plane)
        var other = wall
        other.points = MapPlanePoints(wall.points.third, wall.points.second, wall.points.first)
        let back = adding(wall).withoutUnusedFaces(dialect: dialect)
        let front = adding(other).withoutUnusedFaces(dialect: dialect)
        guard let back else { return (self, nil) }
        guard let front else { return (nil, self) }
        return (front, back)
    }

    /// Returns the brush with one more face.
    ///
    /// - Parameter face: The face.
    /// - Returns: The new brush.
    private func adding(_ face: MapDocument.Face) -> MapDocument.Brush {
        var brush = self
        brush.faces.append(face)
        return brush
    }

    /// Returns the brush without the faces that add nothing to it, or `nil` when it encloses nothing.
    ///
    /// - Parameter dialect: How the map's game reads the numbers.
    /// - Returns: The brush.
    private func withoutUnusedFaces(dialect: MapDialect) -> MapDocument.Brush? {
        let shape = BrushShape(self, dialect: dialect)
        guard shape.problem == nil else { return nil }
        var brush = self
        brush.faces = shape.faces.map { faces[$0.index] }
        return brush
    }
}
