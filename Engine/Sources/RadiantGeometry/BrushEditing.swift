// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Select_ApplyMatrix, id's q3radiant/SELECT.CPP; Brush_MoveVertex's checks and Brush_SplitBrushByFace, id's
// q3radiant/Brush.cpp and CSG.CPP
public import RadiantMap
import simd

extension MapDocument.Brush {
    /// Makes a brush that fills a box.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - model: A face whose texture, flags, settings and texture scale the new faces get, or `nil` for a texture that
    ///     no game has.
    ///   - format: The map's format.
    /// - Returns: The brush: its top, bottom, east, west, north and south.
    public static func filling(_ box: MapBox, like model: MapDocument.Face?, format: MapFormat) -> MapDocument.Brush {
        let (low, high) = (box.minimum, box.maximum)
        let walls: [MapPlanePoints] = [
            MapPlanePoints([low.x, high.y, high.z], [high.x, high.y, high.z], [high.x, low.y, high.z]),
            MapPlanePoints([high.x, low.y, low.z], [high.x, high.y, low.z], [low.x, high.y, low.z]),
            MapPlanePoints([high.x, low.y, high.z], [high.x, high.y, high.z], [high.x, high.y, low.z]),
            MapPlanePoints([low.x, high.y, low.z], [low.x, high.y, high.z], [low.x, low.y, high.z]),
            MapPlanePoints([high.x, high.y, low.z], [high.x, high.y, high.z], [low.x, high.y, high.z]),
            MapPlanePoints([low.x, low.y, high.z], [high.x, low.y, high.z], [high.x, low.y, low.z]),
        ]
        let sample = model?.projection.format == format ? model?.projection : nil
        let normals: [SIMD3<Double>] = [[0, 0, 1], [0, 0, -1], [1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0]]
        return MapDocument.Brush(
            faces: zip(walls, normals).map { points, normal in
                MapDocument.Face(
                    points: points, texture: model?.texture ?? "none",
                    projection: .plain(
                        like: sample ?? .plain(in: format), facing: FacePlane(normal: normal, distance: 0)),
                    flags: model?.flags, settings: model?.settings ?? [])
            })
    }

    /// Returns the brush after a change to all of it.
    ///
    /// A wall that no longer has whole points gets three that are far apart and have a fraction along one axis only, or
    /// whole points close to it for a game that reads only those. In such a game a face that adds nothing to the brush,
    /// and can't have whole points where it is, is left out.
    ///
    /// - Parameters:
    ///   - change: The change.
    ///   - dialect: How the map's game reads the numbers.
    ///   - locksTextures: `true` to keep every texture where it is on its wall.
    /// - Returns: The new brush, or `nil` when it would enclose nothing.
    public func transformed(
        by change: MapTransform, dialect: MapDialect, locksTextures: Bool
    ) -> MapDocument.Brush? {
        workedOut(change, dialect: dialect, locksTextures: locksTextures).map(applying)
    }

    /// Works out a change to all of the brush, without making the new brush.
    ///
    /// This can be done for many brushes on all cores at once. Making brushes can't: each counts a reference to its
    /// textures' names, which many brushes share, and the cores would wait for each other.
    ///
    /// - Parameters:
    ///   - change: The change.
    ///   - dialect: How the map's game reads the numbers.
    ///   - locksTextures: `true` to keep every texture where it is on its wall.
    /// - Returns: The change for ``applying(_:)``, or `nil` when the brush would enclose nothing.
    public func workedOut(_ change: MapTransform, dialect: MapDialect, locksTextures: Bool) -> BrushChange? {
        movedExactly(by: change, dialect: dialect, locksTextures: locksTextures)
            ?? changed(dialect: dialect, locksTextures: locksTextures) { _ in change }
    }

    /// Returns the brush with a change made to it.
    ///
    /// - Parameter change: The change, worked out for this brush.
    /// - Returns: The new brush.
    public func applying(_ change: BrushChange) -> MapDocument.Brush {
        var result = self
        for (index, wall) in change.walls.enumerated() {
            result.faces[index].points = wall.points
            result.faces[index].projection = wall.projection
        }
        if !change.dropped.isEmpty {
            result.faces = result.faces.indices.filter { !change.dropped.contains($0) }.map { result.faces[$0] }
        }
        return result
    }

    /// Finds the walls whose texture slides although it is locked, after a change to the whole brush.
    ///
    /// The oldest format can only lay a texture along the axis the compiler chooses for a wall. When a wall faces two
    /// axes alike, a turn can make the compiler choose the other one, and then no numbers hold the texture in place.
    ///
    /// - Parameters:
    ///   - change: The change.
    ///   - result: The change as it was worked out for the brush.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The walls' positions in the new brush.
    public func slidingWalls(
        after change: MapTransform, in result: BrushChange, dialect: MapDialect
    ) -> [Int] {
        // A move by whole units changes no wall's direction.
        if change.isMove, change.offset.isWhole, result.dropped.isEmpty { return [] }
        let walls = result.used
        var normals: [SIMD3<Double>]?
        return walls.indices.filter { index in
            guard case .standard = walls[index].projection,
                let new = FacePlane(walls[index].points, snaps: dialect.snapsPlanes)
            else { return false }
            let sizes = [new.normal.x, new.normal.y, new.normal.z].map(abs).sorted()
            guard sizes[2] - sizes[1] < 1e-4 else { return false }
            // A face can have been left out, so the wall before is the one that faced the same way.
            let before = normals ?? faces.map { FacePlane($0.points, snaps: dialect.snapsPlanes)?.normal ?? .zero }
            normals = before
            let match = { (old: SIMD3<Double>) in change.carried(old).unit?.dot(new.normal) ?? -1 }
            guard let old = before.max(by: { match($0) < match($1) }), old != .zero else { return false }
            var axis = SIMD3<Double>.zero
            axis[FacePlane(normal: old, distance: 0).textureAxis] = 1
            return abs(change.turned(axis)[new.textureAxis]) < 0.5
        }
    }

    /// Returns the brush after a move that can't change its shape, which is most of them.
    ///
    /// Whole points moved by whole units keep every wall's direction to the last digit, so there is no polygon to work
    /// out. That matters when a thousand brushes are dragged.
    ///
    /// - Parameters:
    ///   - change: The change.
    ///   - dialect: How the map's game reads the numbers.
    ///   - locksTextures: `true` to keep every texture where it is on its wall.
    /// - Returns: The change, or `nil` when it isn't such a move, or could take the brush out of the map.
    private func movedExactly(
        by change: MapTransform, dialect: MapDialect, locksTextures: Bool
    ) -> BrushChange? {
        guard change.isMove, change.offset.isWhole else { return nil }
        let limit = MapPoint(repeating: BrushShape.farthest / 4)
        for index in faces.indices {
            let points = faces[index].points
            guard points.isWhole, all(abs(points.second) .< limit), all(abs(change(points.second)) .< limit) else {
                return nil
            }
        }
        var walls = BrushWall.walls(of: self)
        for index in walls.indices {
            let (points, projection) = (walls[index].points, walls[index].projection)
            let new = points.map { $0 + change.offset }
            walls[index].points = new
            guard locksTextures, let before = FacePlane(points, snaps: dialect.snapsPlanes),
                let after = FacePlane(new, snaps: dialect.snapsPlanes)
            else { continue }
            let lock = TextureLock(
                change: change, before: before, after: after, center: points.second, dialect: dialect)
            walls[index].projection = lock.locked(projection)
        }
        return BrushChange(walls: walls)
    }

    /// Returns the brush after a move of some of its walls, which makes it larger or smaller.
    ///
    /// - Parameters:
    ///   - moved: The faces' positions in the brush.
    ///   - offset: How far they move.
    ///   - dialect: How the map's game reads the numbers.
    ///   - locksTextures: `true` to keep the textures of the moved walls in place on them.
    /// - Returns: The new brush, or `nil` when it would enclose nothing.
    public func movingFaces(
        _ moved: Set<Int>, by offset: MapPoint, dialect: MapDialect, locksTextures: Bool
    ) -> MapDocument.Brush? {
        changed(dialect: dialect, locksTextures: locksTextures) { moved.contains($0) ? .move(by: offset) : nil }
            .map(applying)
    }

    /// Changes each wall by itself.
    ///
    /// - Parameters:
    ///   - dialect: How the map's game reads the numbers.
    ///   - locksTextures: `true` to keep the textures in place.
    ///   - change: Returns the change to a face, or `nil` to leave it as it is.
    /// - Returns: The change, or `nil` when the brush would enclose nothing. A brush that was broken before is changed
    ///   all the same.
    private func changed(
        dialect: MapDialect, locksTextures: Bool, _ change: (Int) -> MapTransform?
    ) -> BrushChange? {
        var walls = BrushWall.walls(of: self)
        let shape = BrushShape(walls, dialect: dialect)
        let polygons = Dictionary(uniqueKeysWithValues: shape.faces.map { ($0.index, $0) })
        var dropped: Set<Int> = []
        for index in walls.indices {
            guard let change = change(index) else { continue }
            guard change.inverse != nil else { return nil }
            let (points, projection) = (walls[index].points, walls[index].projection)
            let polygon = polygons[index]
            walls[index].points = Self.points(points, polygon: polygon, after: change, dialect: dialect)
            if dialect.hasWholePoints, polygon == nil, shape.problem == nil,
                !points.map({ change($0).tidied() }).isWhole
            {
                // A face that adds nothing has no corners to stay close to. Rounded, it could cut into the brush.
                dropped.insert(index)
                continue
            }
            guard locksTextures, let before = polygon?.plane ?? FacePlane(points, snaps: dialect.snapsPlanes),
                let after = FacePlane(walls[index].points, snaps: dialect.snapsPlanes)
            else {
                walls[index].projection = TextureLock.unlocked(projection, by: change)
                continue
            }
            let center = polygon.map { $0.corners.reduce(.zero, +) / Double($0.corners.count) } ?? points.second
            let lock = TextureLock(change: change, before: before, after: after, center: center, dialect: dialect)
            walls[index].projection = lock.locked(projection)
        }
        guard shape.problem == nil else { return BrushChange(walls: walls) }
        let result = BrushChange(walls: walls, dropped: dropped)
        return BrushShape(result.used, dialect: dialect).problem == nil ? result : nil
    }

    /// Returns the three points of a wall after a change.
    ///
    /// - Parameters:
    ///   - old: The wall's points before.
    ///   - polygon: Its polygon, or `nil` when it has none.
    ///   - change: The change.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The points.
    private static func points(
        _ old: MapPlanePoints, polygon: BrushShape.Face?, after change: MapTransform, dialect: MapDialect
    ) -> MapPlanePoints {
        var points = old.map { change($0).tidied() }
        // A mirror image turns the points' order around, and with it the side the wall faces.
        if change.isMirrored { points = MapPlanePoints(points.third, points.second, points.first) }
        if points.isWhole { return points }
        let rounded = points.map { $0.rounded(.toNearestOrAwayFromZero) }
        guard let polygon else { return dialect.hasWholePoints ? rounded : points }
        let corners = polygon.corners.map { change($0) }
        guard let normal = change.carried(polygon.plane.normal).unit else { return points }
        if dialect.hasWholePoints { return WallPoints.whole(near: corners, facing: normal) ?? rounded }
        return WallPoints.spread(over: corners, facing: normal)?.map { $0.tidied() } ?? points
    }
}

extension MapDocument.Patch {
    /// Returns the patch after a change to all of it.
    ///
    /// Its texture stays in place, as its points say where it lies.
    ///
    /// - Parameter change: The change.
    /// - Returns: The new patch.
    public func transformed(by change: MapTransform) -> MapDocument.Patch {
        var result = self
        for column in result.shape.columns.indices {
            for row in result.shape.columns[column].indices {
                let point = result.shape.columns[column][row].position
                result.shape.columns[column][row].position = change(point).tidied()
            }
        }
        // A mirror image would look to the other side.
        if change.isMirrored { result.shape.columns.reverse() }
        return result
    }
}

extension MapFaceProjection {
    /// Returns a placement of a format to take the scale from: a texel, or 1/128 of the picture, for each unit.
    ///
    /// - Parameter format: The format.
    /// - Returns: The placement.
    fileprivate static func plain(in format: MapFormat) -> MapFaceProjection {
        switch format {
        case .standard: .standard(MapTextureProjection(shift: .zero, rotation: 0, scale: .one))
        case .valve:
            .valve(
                MapValveProjection(
                    horizontal: [1, 0, 0], vertical: [0, -1, 0], shift: .zero, rotation: 0, scale: .one))
        case .brushPrimitives: .primitive(MapTextureMatrix(s: [1.0 / 128, 0, 0], t: [0, 1.0 / 128, 0]))
        }
    }

    /// Returns an unturned, unshifted placement for a new wall.
    ///
    /// - Parameters:
    ///   - model: A placement with the format and the scale to use.
    ///   - plane: The wall's plane.
    /// - Returns: The placement.
    static func plain(like model: MapFaceProjection, facing plane: FacePlane) -> MapFaceProjection {
        switch model {
        case .standard(let old): return .standard(MapTextureProjection(shift: .zero, rotation: 0, scale: old.scale))
        case .valve(let old):
            let (horizontal, vertical) = TexturePlacement.axes[plane.textureAxis]
            return .valve(
                MapValveProjection(
                    horizontal: horizontal, vertical: vertical, shift: .zero, rotation: 0, scale: old.scale))
        case .primitive(let old):
            let sizes = [old.s, old.t].map { ($0.x * $0.x + $0.y * $0.y).squareRoot() }
            return .primitive(MapTextureMatrix(s: [sizes[0], 0, 0], t: [0, sizes[1], 0]))
        }
    }
}
