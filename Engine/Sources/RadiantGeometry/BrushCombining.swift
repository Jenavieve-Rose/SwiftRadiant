// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CSG_MakeHollow and Brush_Merge, id's q3radiant/CSG.CPP
public import RadiantMap

/// Why brushes can't be combined.
public enum CombiningProblem: Error, Equatable, Sendable {
    /// One of them encloses nothing, so there is nothing to combine.
    case brokenBrush

    /// The walls of a hollow brush would leave no room inside.
    case wallsTooThick

    /// The walls of a hollow brush would have no thickness.
    case wallsTooThin

    /// The brushes together aren't one proper shape: there is a corner, a dent or a gap.
    case notOneShape

    /// Walls on one plane have different textures. Only pieces that are joined again are held to this.
    case differentTextures

    /// The brushes have no space in common.
    case nothingShared

    /// A curve doesn't have the odd number of points along each side that the compilers need.
    case brokenPatch
}

extension MapDocument.Brush {
    /// How thin a leftover may be and still count as nothing, when brushes are compared.
    private static let thinnest = 0.05

    /// How thick the walls of a hollow brush are at least, so that the compilers don't take both their sides for one.
    private static let thinnestWall = 0.1

    // MARK: Hollow

    /// Makes a room of the brush.
    ///
    /// The walls meet without overlapping: each is cut from what the ones before left over.
    ///
    /// - Parameters:
    ///   - thickness: How thick the walls are, in the map's units.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: A brush for each wall, in the order of the brush's faces. Its last face is the one inside the room,
    ///   which shows what the wall shows outside.
    /// - Throws: ``CombiningProblem`` when there is no room for such walls, or one of them would be gone.
    public func hollowed(thickness: Double, dialect: MapDialect) throws(CombiningProblem) -> [MapDocument.Brush] {
        guard thickness > 0 else { throw .wallsTooThin }
        let shape = BrushShape(self, dialect: dialect)
        guard shape.problem == nil else { throw .brokenBrush }
        guard thickness < shape.box.size.max() else { throw .wallsTooThick }
        var (rest, walls) = (self, [MapDocument.Brush]())
        for face in shape.faces {
            let old = faces[face.index]
            let points = old.points.map { ($0 - face.plane.normal * thickness).tidied() }
            guard let parts = rest.cut(by: points, cap: old, dialect: dialect), var back = parts.back else {
                throw .wallsTooThick
            }
            if var front = parts.front {
                front.faces[front.faces.count - 1].projection = old.projection
                back.faces[back.faces.count - 1].projection = old.projection
                walls.append(front)
            }
            rest = back
        }
        // Where walls go to whole units, a thin one can end up on the old wall, which would leave the room open.
        let room = BrushShape(rest, dialect: dialect).faces.flatMap(\.corners)
        let isClosed = shape.faces.allSatisfy { face in
            room.allSatisfy { face.plane.height(of: $0) < -Self.thinnestWall }
        }
        guard isClosed, !room.isEmpty else { throw .wallsTooThin }
        return walls
    }

    // MARK: Merge

    /// Joins brushes into one.
    ///
    /// They may overlap. Of walls on one plane the largest gives the new wall its texture.
    ///
    /// - Parameters:
    ///   - brushes: The brushes.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The new brush.
    /// - Throws: ``CombiningProblem/notOneShape`` when the brushes together aren't one proper brush.
    public static func merged(
        _ brushes: [MapDocument.Brush], dialect: MapDialect
    ) throws(CombiningProblem) -> MapDocument.Brush {
        try merged(
            brushes, shapes: brushes.map { BrushShape($0, dialect: dialect) }, dialect: dialect,
            needsSameTextures: false)
    }

    /// Joins brushes into one.
    ///
    /// - Parameters:
    ///   - brushes: The brushes.
    ///   - shapes: Their shapes.
    ///   - dialect: How the map's game reads the numbers.
    ///   - needsSameTextures: Whether walls on one plane must look the same.
    /// - Returns: The new brush.
    /// - Throws: ``CombiningProblem`` when it can't be made.
    static func merged(
        _ brushes: [MapDocument.Brush], shapes: [BrushShape], dialect: MapDialect, needsSameTextures: Bool
    ) throws(CombiningProblem) -> MapDocument.Brush {
        guard !shapes.isEmpty, shapes.allSatisfy({ $0.problem == nil }) else { throw .brokenBrush }
        let corners = shapes.flatMap { $0.faces.flatMap(\.corners) }
        var walls: [(face: MapDocument.Face, plane: FacePlane, area: Double)] = []
        for (brush, shape) in zip(brushes, shapes) {
            for wall in shape.faces where corners.allSatisfy({ wall.plane.height(of: $0) < thinnest }) {
                let (face, area) = (brush.faces[wall.index], wall.area)
                guard let known = walls.firstIndex(where: { $0.plane.isAlmost(wall.plane) }) else {
                    walls.append((face, wall.plane, area))
                    continue
                }
                if needsSameTextures, !face.looksLike(walls[known].face) { throw .differentTextures }
                if area > walls[known].area { walls[known] = (face, wall.plane, area) }
            }
        }
        var result = brushes[0]
        result.faces = walls.map(\.face)
        let shape = BrushShape(result, dialect: dialect)
        guard shape.problem == nil else { throw .notOneShape }
        result.faces = shape.faces.map { walls[$0.index].face }
        // With every brush cut out of the new one, nothing may be left.
        var rest = [result]
        for (brush, shape) in zip(brushes, shapes) {
            rest = rest.flatMap { $0.pieces(without: BrushCutter(brush, shape), dialect: dialect.exact) ?? [$0] }
        }
        guard rest.allSatisfy({ BrushShape($0, dialect: dialect.exact).isThin(thinnest) }) else { throw .notOneShape }
        return result
    }

    // MARK: Intersect

    /// Returns what brushes share.
    ///
    /// - Parameters:
    ///   - brushes: The brushes.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: A brush that fills the space inside all of them. Each wall is one that a brush had.
    /// - Throws: ``CombiningProblem/nothingShared`` when there is no such space.
    public static func shared(
        by brushes: [MapDocument.Brush], dialect: MapDialect
    ) throws(CombiningProblem) -> MapDocument.Brush {
        guard var result = brushes.first,
            brushes.allSatisfy({ BrushShape($0, dialect: dialect).problem == nil })
        else { throw .brokenBrush }
        result.faces = brushes.flatMap(\.faces)
        let shape = BrushShape(result, dialect: dialect)
        guard shape.problem == nil, !shape.isThin(FacePlane.distanceEpsilon) else { throw .nothingShared }
        result.faces = shape.faces.map { result.faces[$0.index] }
        return result
    }
}

extension MapDocument.Face {
    /// Returns `true` if two faces on one plane look the same; otherwise, `false`.
    ///
    /// - Parameter other: The other face.
    /// - Returns: `true` if only their points differ.
    fileprivate func looksLike(_ other: MapDocument.Face) -> Bool {
        texture == other.texture && projection == other.projection && flags == other.flags
            && settings == other.settings
    }
}

extension BrushShape {
    /// Returns `true` if the brush is no thicker than a limit in one direction; otherwise, `false`.
    ///
    /// - Parameter limit: The limit.
    /// - Returns: `true` if all corners are that close to one wall.
    fileprivate func isThin(_ limit: Double) -> Bool {
        guard problem == nil else { return true }
        let corners = faces.flatMap(\.corners)
        return faces.contains { face in corners.allSatisfy { face.plane.height(of: $0) >= -limit } }
    }
}

extension BrushShape.Face {
    /// The polygon's area.
    fileprivate var area: Double {
        guard let first = corners.first else { return 0 }
        let sum = zip(corners.dropFirst(), corners.dropFirst(2)).reduce(SIMD3<Double>.zero) { sum, pair in
            sum + (pair.0 - first).cross(pair.1 - first)
        }
        return sum.length / 2
    }
}

extension FacePlane {
    /// Returns `true` if two walls that all corners are behind lie on one plane for a mapper; otherwise, `false`.
    ///
    /// - Parameter other: The other wall's plane.
    /// - Returns: `true` if they are the same within a few hundredths of a unit.
    fileprivate func isAlmost(_ other: FacePlane) -> Bool {
        normal.dot(other.normal) > 1 - 1e-7 && abs(distance - other.distance) < 0.05
    }
}
