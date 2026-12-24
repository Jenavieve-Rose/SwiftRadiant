// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Brush_Subtract, Brush_MergeListPairs and CSG_Subtract, id's q3radiant/CSG.CPP
public import RadiantMap

/// A brush that is cut out of others.
///
/// It is worked out once, however many brushes it cuts.
///
/// ```swift
/// let door = BrushCutter(brush, dialect: dialect)
/// for wall in walls { pieces += wall.subtracting([door].compactMap(\.self), dialect: dialect) ?? [wall] }
/// ```
public struct BrushCutter: Sendable {
    /// The brush.
    fileprivate let brush: MapDocument.Brush

    /// Its shape.
    fileprivate let shape: BrushShape

    /// Takes a brush, or returns `nil` for one that encloses nothing.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - dialect: How the map's game reads the numbers.
    public init?(_ brush: MapDocument.Brush, dialect: MapDialect) {
        self.init(brush, BrushShape(brush, dialect: dialect))
        guard shape.problem == nil else { return nil }
    }

    /// Takes a brush whose shape is known.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - shape: Its shape, which encloses something.
    init(_ brush: MapDocument.Brush, _ shape: BrushShape) {
        self.brush = brush
        self.shape = shape
    }
}

extension MapDocument.Brush {
    /// Cuts other brushes out of this one.
    ///
    /// The pieces don't overlap. Those that make one proper brush are joined again where their textures agree.
    ///
    /// - Parameters:
    ///   - cutters: The other brushes.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: What is left: nothing when the others cover this one. It is `nil` when none of them shares any space
    ///   with it, so that this one stays as it is.
    public func subtracting(_ cutters: [BrushCutter], dialect: MapDialect) -> [MapDocument.Brush]? {
        let box = BrushShape(self, dialect: dialect).box
        var pieces = [self]
        var isCut = false
        for cutter in cutters where cutter.shape.box.sharesSpace(with: box) {
            pieces = pieces.flatMap { piece in
                guard let parts = piece.pieces(without: cutter, dialect: dialect) else { return [piece] }
                isCut = true
                return parts
            }
        }
        return isCut ? Self.rejoined(pieces, dialect: dialect) : nil
    }

    /// Cuts another brush out of this one, wall by wall.
    ///
    /// - Parameters:
    ///   - cutter: The other brush.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The pieces, or `nil` when the two don't share any space.
    func pieces(without cutter: BrushCutter, dialect: MapDialect) -> [MapDocument.Brush]? {
        var (rest, pieces) = (self, [MapDocument.Brush]())
        for wall in cutter.shape.faces {
            var points = cutter.brush.faces[wall.index].points
            if dialect.hasWholePoints, !points.isWhole {
                // All brushes that this wall cuts must be cut along the same plane.
                points = WallPoints.whole(near: wall.corners, facing: wall.plane.normal) ?? points
            }
            guard let parts = rest.cut(by: points, dialect: dialect), let back = parts.back else { return nil }
            if let front = parts.front { pieces.append(front) }
            rest = back
        }
        return pieces
    }

    /// Joins pieces that make one proper brush, where their textures agree.
    ///
    /// id's editor joins them whatever their textures are.
    ///
    /// - Parameters:
    ///   - pieces: The pieces.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The brushes: no two of them can be joined.
    static func rejoined(_ pieces: [MapDocument.Brush], dialect: MapDialect) -> [MapDocument.Brush] {
        var done: [(brush: MapDocument.Brush, shape: BrushShape)] = []
        for piece in pieces {
            var new = (brush: piece, shape: BrushShape(piece, dialect: dialect))
            // A larger piece may fit one that the smaller didn't.
            while let (index, joined) = partner(of: new, among: done, dialect: dialect) {
                done.remove(at: index)
                new = (joined, BrushShape(joined, dialect: dialect))
            }
            done.append(new)
        }
        return done.map(\.brush)
    }

    /// Finds a piece that makes one proper brush with another one.
    ///
    /// - Parameters:
    ///   - piece: The piece, with its shape.
    ///   - others: The pieces to look among.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The found piece's position and the brush the two make, or `nil` when none fits.
    private static func partner(
        of piece: (brush: MapDocument.Brush, shape: BrushShape),
        among others: [(brush: MapDocument.Brush, shape: BrushShape)], dialect: MapDialect
    ) -> (index: Int, joined: MapDocument.Brush)? {
        for (index, other) in others.enumerated() where piece.shape.meets(other.shape) {
            let joined = try? merged(
                [other.brush, piece.brush], shapes: [other.shape, piece.shape], dialect: dialect,
                needsSameTextures: true)
            if let joined { return (index, joined) }
        }
        return nil
    }
}

extension BrushShape {
    /// Returns `true` if the brush could make one proper brush with another; otherwise, `false`.
    ///
    /// That takes two walls of one size that lie against each other. It is quick to find out, and few pieces of a
    /// brush that was cut have it.
    ///
    /// - Parameter other: The other brush's shape.
    /// - Returns: `true` if there are two such walls.
    fileprivate func meets(_ other: BrushShape) -> Bool {
        faces.contains { face in
            other.faces.contains {
                face.plane.normal.dot($0.plane.normal) < -1 + 1e-7
                    && abs(face.plane.distance + $0.plane.distance) < 0.05
                    && face.box.isAlmost($0.box)
            }
        }
    }
}

extension BrushShape.Face {
    /// The box around the wall.
    fileprivate var box: MapBox { corners.reduce(into: .empty) { $0.insert($1) } }
}

extension MapBox {
    /// Returns `true` if two boxes are the same for a mapper; otherwise, `false`.
    ///
    /// - Parameter other: The other box.
    /// - Returns: `true` if no side is more than 0.05 from the other's.
    fileprivate func isAlmost(_ other: MapBox) -> Bool {
        (0..<3).allSatisfy {
            abs(minimum[$0] - other.minimum[$0]) < 0.05 && abs(maximum[$0] - other.maximum[$0]) < 0.05
        }
    }
}
