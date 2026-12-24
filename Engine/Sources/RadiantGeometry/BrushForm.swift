// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Brush_MakeSided, Brush_MakeSidedCone and Brush_MakeSidedSphere, id's q3radiant/Brush.cpp. Ours fill the box
// they are drawn in, and the arch and the wedge are new
import Foundation
public import RadiantMap

/// A shape that can be drawn as one brush, or as a few.
///
/// ```swift
/// let blocks = BrushForm.arch.brushes(
///     filling: box, along: nil, sides: 8, thickness: 16, like: face, format: .standard, dialect: dialect)
/// ```
public enum BrushForm: CaseIterable, Hashable, Sendable {
    /// A box.
    case box

    /// A ramp: a box without one of its upper edges.
    case wedge

    /// A post, or a log.
    case cylinder

    /// A round base with a point above its middle.
    case cone

    /// A ball.
    case sphere

    /// Half a ring of blocks that stands on its ends.
    case arch

    /// The numbers of sides that the form can have, or `nil` for one without a choice.
    ///
    /// A sphere has as many around it, and half as many from top to bottom. An arch has as many blocks.
    public var sides: ClosedRange<Int>? {
        switch self {
        case .box, .wedge: nil
        case .cylinder, .cone: 3...32
        case .sphere: 4...16
        case .arch: 2...32
        }
    }

    /// Makes the brushes of the form.
    ///
    /// Corners are on whole units, except those of a sphere in a game that reads fractions.
    ///
    /// - Parameters:
    ///   - box: The box to fill.
    ///   - axis: The axis that the view looks along where the form was drawn, or `nil` for the 3D view. A cylinder, an
    ///     arch and a wedge go through the box along it. Seen from above, an arch and a wedge go along the shorter side.
    ///   - sides: The number of sides, which is brought into ``sides``.
    ///   - thickness: How thick an arch is, in the map's units.
    ///   - model: A face whose texture, flags, settings and texture scale the new faces get, or `nil` for a texture that
    ///     no game has.
    ///   - format: The map's format.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The brushes. When the box is too small for the form, it is filled with one brush.
    public func brushes(
        filling box: MapBox, along axis: MapAxis?, sides: Int, thickness: Double, like model: MapDocument.Face?,
        format: MapFormat, dialect: MapDialect
    ) -> [MapDocument.Brush] {
        let plain = MapDocument.Brush.filling(box, like: model, format: format)
        guard self != .box, all(box.size .> 0) else { return [plain] }
        let count = self.sides.map { min(max(sides, $0.lowerBound), $0.upperBound) } ?? 0
        let solids = corners(
            in: BoxFrame(box, along: self.axis(for: axis, in: box)), sides: count, thickness: thickness)
        let isRounded = self != .sphere || dialect.hasWholePoints
        let made = solids.compactMap { corners -> MapDocument.Brush? in
            let corners = corners.map { isRounded ? $0.rounded(.toNearestOrAwayFromZero) + 0 : $0.tidied() }
            return MapDocument.Brush.around(corners, like: plain.faces[0], dialect: dialect)
        }
        return made.count == solids.count ? made : [plain]
    }

    /// Returns the axis that the form goes through its box along.
    ///
    /// - Parameters:
    ///   - view: The axis that the view looks along, or `nil` for the 3D view.
    ///   - box: The box.
    /// - Returns: The axis.
    private func axis(for view: MapAxis?, in box: MapBox) -> MapAxis {
        switch self {
        case .box, .cone, .sphere: .z
        case .cylinder: view ?? .z
        case .wedge, .arch: view == nil || view == .z ? (box.size.x < box.size.y ? .x : .y) : view ?? .y
        }
    }

    // MARK: Corners

    /// Returns the corners of each brush.
    ///
    /// - Parameters:
    ///   - frame: The box.
    ///   - sides: The number of sides.
    ///   - thickness: How thick an arch is.
    /// - Returns: The corners, brush by brush.
    private func corners(in frame: BoxFrame, sides: Int, thickness: Double) -> [[MapPoint]] {
        switch self {
        case .box: return [frame.prism([[-1, -1], [1, -1], [1, 1], [-1, 1]])]
        case .wedge: return [frame.prism([[-1, -1], [1, -1], [1, 1]])]
        case .cylinder: return [frame.prism(Self.ring(sides))]
        case .cone: return [Self.ring(sides).map { frame.point($0, -1) } + [frame.point(.zero, 1)]]
        case .sphere:
            let levels = max(2, (sides + 2) / 4 * 2)
            let rings = (1..<levels).flatMap { level in
                let angle = Double(level) / Double(levels) * .pi
                return Self.ring(sides).map { frame.point($0 * sin(angle), -cos(angle)) }
            }
            return [rings + [frame.point(.zero, -1), frame.point(.zero, 1)]]
        case .arch:
            let outer = (0...sides).map { step -> SIMD2<Double> in
                let angle = Double(step) / Double(sides) * .pi
                return SIMD2(-cos(angle), sin(angle))
            }
            // An odd number of blocks has a flat top, which goes to the box's top too.
            let top = outer.map(\.y).max() ?? 1
            let radius = SIMD2(frame.half.x, frame.half.y * 2)
            let hole = (radius - thickness).clamped(lowerBound: .zero, upperBound: radius) / radius
            let places = outer.map { point -> (outer: SIMD2<Double>, inner: SIMD2<Double>) in
                let point = SIMD2(point.x, point.y / top)
                let inner = point * hole
                return (SIMD2(point.x, point.y * 2 - 1), SIMD2(inner.x, inner.y * 2 - 1))
            }
            return zip(places, places.dropFirst()).map { start, end in
                frame.prism([start.outer, end.outer, end.inner, start.inner])
            }
        }
    }

    /// Returns the corners of a round outline with flat sides.
    ///
    /// - Parameter sides: The number of sides.
    /// - Returns: The corners, which touch all four sides of the square from −1 to 1. With an even number of sides,
    ///   one lies flat on the lower side.
    private static func ring(_ sides: Int) -> [SIMD2<Double>] {
        let round = (0..<sides).map { step -> SIMD2<Double> in
            let angle = (Double(step) + 0.5) / Double(sides) * 2 * .pi - .pi / 2
            return SIMD2(cos(angle), sin(angle))
        }
        let low = round.reduce(SIMD2(repeating: .infinity)) { pointwiseMin($0, $1) }
        let high = round.reduce(SIMD2(repeating: -.infinity)) { pointwiseMax($0, $1) }
        return round.map { ($0 - low) / (high - low) * 2 - 1 }
    }
}

extension MapDocument.Brush {
    /// Makes the brush that has some corners.
    ///
    /// - Parameters:
    ///   - corners: The corners. Those that lie inside the others are left out.
    ///   - model: A face whose texture, flags, settings and texture scale every wall gets.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The brush, or `nil` when the corners enclose nothing.
    static func around(
        _ corners: [MapPoint], like model: MapDocument.Face, dialect: MapDialect
    ) -> MapDocument.Brush? {
        var places: [MapPoint] = []
        for corner in corners { _ = BrushCorners.position(of: corner, in: &places) }
        guard let walls = ConvexHull.walls(around: places) else { return nil }
        var brush = MapDocument.Brush(faces: [])
        for wall in walls {
            guard let points = WallPoints.through(wall.map { places[$0] }, dialect: dialect),
                let plane = FacePlane(points, snaps: dialect.snapsPlanes)
            else { return nil }
            var face = model
            face.points = points
            face.projection = .plain(like: model.projection, facing: plane)
            brush.faces.append(face)
        }
        let shape = BrushShape(brush, dialect: dialect)
        guard shape.problem == nil else { return nil }
        brush.faces = shape.faces.map { brush.faces[$0.index] }
        return brush
    }
}
