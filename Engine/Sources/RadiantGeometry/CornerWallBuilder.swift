// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantMap

/// Makes the walls of a brush whose corners moved.
struct CornerWallBuilder {
    /// How far a locked texture may slide, in texels, before it counts.
    private static let largestSlide = 0.55

    /// The brush's corners before.
    let corners: BrushCorners

    /// The position of each corner in ``points``.
    let places: [Int]

    /// The new places.
    let points: [MapPoint]

    /// How far corners move, or `nil` to make every wall from its corners.
    let offset: MapPoint?

    /// How the map's game reads the numbers.
    let dialect: MapDialect

    /// Whether a texture turns with its wall.
    let locksTextures: Bool

    /// Makes a wall.
    ///
    /// - Parameters:
    ///   - face: The face it comes from.
    ///   - source: That face as a wall.
    ///   - wall: The new wall's corners.
    /// - Returns: The new face, which is the old one when it lies on the same plane, and whether its locked texture
    ///   slid. It is `nil` when the corners give no plane.
    func face(
        _ face: MapDocument.Face, from source: CornerWall, corners wall: [Int]
    ) -> (face: MapDocument.Face, slides: Bool)? {
        let around = wall.map { points[$0] }
        guard let normal = ConvexHull.normal(of: around),
            let before = FacePlane(face.points, snaps: dialect.snapsPlanes)
        else { return nil }
        let kept = keptPoints(face.points, on: before, from: source, corners: around, facing: normal)
        if kept == face.points { return (face, false) }
        guard let points = kept ?? WallPoints.through(around, dialect: dialect),
            let after = FacePlane(points, snaps: dialect.snapsPlanes)
        else { return nil }
        var result = face
        result.points = points
        // The texture stays where the wall still has a corner that didn't move.
        let anchors = source.before.filter { wall.contains(places[$0]) }
        let still = anchors.filter { corners.points[$0] == self.points[places[$0]] }
        guard let anchor = still.first ?? anchors.first else { return (result, false) }
        let turn = MapTransform.turn(
            from: before.normal, to: after.normal, taking: corners.points[anchor], to: self.points[places[anchor]])
        guard locksTextures else {
            if !isLaidFlat(face.projection, on: after) {
                result.projection = TextureLock.unlocked(face.projection, by: turn)
            }
            return (result, false)
        }
        let lock = TextureLock(
            change: turn, before: before, after: after, center: corners.points[anchor], dialect: dialect)
        result.projection = lock.locked(face.projection)
        let old = TexturePlacement(face.projection, on: before, dialect: dialect)
        let new = TexturePlacement(result.projection, on: after, dialect: dialect)
        let slides = anchors.contains { corner in
            let point = corners.points[corner]
            let slide =
                old.coordinate(at: point, pictureSize: .one) - new.coordinate(at: turn(point), pictureSize: .one)
            return max(abs(slide.x), abs(slide.y)) > Self.largestSlide
        }
        return (result, slides && isStandard(face.projection))
    }

    /// Returns the points of a wall that lies where it did, or only moves.
    ///
    /// - Parameters:
    ///   - old: The wall's points before.
    ///   - plane: Its plane before.
    ///   - source: The wall before.
    ///   - around: The new wall's corners.
    ///   - normal: The direction the new wall faces.
    /// - Returns: The points, or `nil` when the wall needs new ones.
    private func keptPoints(
        _ old: MapPlanePoints, on plane: FacePlane, from source: CornerWall, corners around: [MapPoint],
        facing normal: SIMD3<Double>
    ) -> MapPlanePoints? {
        guard let offset, plane.normal.dot(normal) > 0.99 else { return nil }
        if source.isStill || around.allSatisfy({ abs(plane.height(of: $0)) < 0.001 }) { return old }
        guard source.isCarried else { return nil }
        let new = old.map { ($0 + offset).tidied() }
        guard new.isWhole || !dialect.hasWholePoints, let after = FacePlane(new, snaps: dialect.snapsPlanes),
            around.allSatisfy({ abs(after.height(of: $0)) < ConvexHull.tolerance })
        else { return nil }
        return new
    }

    /// Returns `true` for the oldest format, the only one that can't hold every texture; otherwise, `false`.
    ///
    /// - Parameter projection: The placement.
    /// - Returns: Whether it is in that format.
    private func isStandard(_ projection: MapFaceProjection) -> Bool {
        if case .standard = projection { true } else { false }
    }

    /// Returns `true` if a texture that isn't locked still shows on its wall; otherwise, `false`.
    ///
    /// Valve's axes stay as they are when a wall leans. Once the wall stands across them, the texture is smeared.
    ///
    /// - Parameters:
    ///   - projection: The placement.
    ///   - plane: The wall's new plane.
    /// - Returns: Whether the texture shows.
    private func isLaidFlat(_ projection: MapFaceProjection, on plane: FacePlane) -> Bool {
        guard case .valve(let valve) = projection else { return true }
        guard let facing = valve.horizontal.cross(valve.vertical).unit else { return true }
        return abs(facing.dot(plane.normal)) > 0.1
    }
}
