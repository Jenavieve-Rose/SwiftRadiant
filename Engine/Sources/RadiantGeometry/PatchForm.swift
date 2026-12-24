// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Patch_BrushToMesh and Patch_GenericMesh, id's q3radiant/PMESH.CPP. Ours fill the brush exactly, where id's
// count their steps in whole units; a sheet lies in the brush's middle, where id's lies at 0; and the sides of a cone
// are straight, where id's bulge
public import RadiantMap

/// A curve that can be made from a brush, whose box it fills.
///
/// ```swift
/// let pipe = PatchForm.cylinder.patch(filling: box, along: .y, points: [3, 3], like: brush.faces.first)
///     .laidNaturally(pictureSize: [128, 128], scale: 1)
/// ```
public enum PatchForm: CaseIterable, Hashable, Sendable {
    /// A flat grid, to be bent or shaped by its points.
    case sheet

    /// A post or a log that is seen from outside. Turned inside out it is a pipe to walk through.
    case cylinder

    /// The round part of an arch or of a niche, which is seen from inside.
    case halfCylinder

    /// A rounded corner that is seen from outside.
    case quarterCylinder

    /// A cylinder that narrows to a point.
    case cone

    /// The largest number of points along a side: an odd one that the compilers read.
    static let mostPoints = (MapPatch.maximumSize - 1) | 1

    /// Makes the curve.
    ///
    /// Its texture coordinates are all 0. ``MapPatch/laidNaturally(pictureSize:scale:)`` sets them.
    ///
    /// - Parameters:
    ///   - box: The box to fill.
    ///   - view: The axis that the view looks along, or `nil` for the 3D view. A sheet faces the view, and the round
    ///     forms go along it, except that a cone always stands. Without a view a sheet lies across the box's thinnest
    ///     side, a half cylinder is an arch along the shorter one, and the others stand.
    ///   - points: The numbers of points: across, which only a sheet uses, and along the curve's length. They are
    ///     brought to odd ones from 3 to 31.
    ///   - model: A face whose texture, flags and settings the curve gets, or `nil` for a texture that no game has.
    /// - Returns: The curve.
    public func patch(
        filling box: MapBox, along view: MapAxis?, points: SIMD2<Int>, like model: MapDocument.Face?
    ) -> MapPatch {
        let frame = BoxFrame(box, along: axis(for: view, in: box))
        let (across, along) = (Self.pointCount(points.x), Self.pointCount(points.y))
        let columns: [[MapPoint]] =
            if self == .sheet {
                Self.steps(across).map { x in Self.steps(along).map { y in frame.point([x, y], 0) } }
            } else {
                outline.map { place in
                    Self.steps(along).map { depth in
                        let width = self == .cone ? (1 - depth) / 2 : 1
                        return frame.point(place * width, depth * frame.outward)
                    }
                }
            }
        return MapPatch(
            texture: model?.texture ?? "none", width: columns.count, height: along,
            flags: model?.flags ?? MapSurfaceFlags(contents: 0, surfaceFlags: 0, value: 0),
            settings: model?.settings ?? [],
            columns: columns.map { $0.map { MapPatchVertex(position: $0.tidied(), textureCoordinate: .zero) } })
    }

    /// Returns the axis that the form goes through its box along.
    ///
    /// - Parameters:
    ///   - view: The axis that the view looks along, or `nil` for the 3D view.
    ///   - box: The box.
    /// - Returns: The axis.
    private func axis(for view: MapAxis?, in box: MapBox) -> MapAxis {
        switch self {
        case .cone: .z
        case .cylinder, .quarterCylinder: view ?? .z
        case .halfCylinder: view ?? (box.size.x < box.size.y ? .x : .y)
        case .sheet:
            // Of sides that are equally thin the last is taken, so that a cube's sheet lies flat.
            view ?? MapAxis.allCases.reversed().min { box.size[$0.rawValue] < box.size[$1.rawValue] } ?? .z
        }
    }

    /// The points around a round form, in a square from −1 to 1.
    ///
    /// Every second one is on the curve, and those between them are where the curve's directions meet.
    private var outline: [SIMD2<Double>] {
        switch self {
        case .sheet: []
        case .cylinder, .cone:
            [[-1, 0], [-1, -1], [0, -1], [1, -1], [1, 0], [1, 1], [0, 1], [-1, 1], [-1, 0]]
        case .halfCylinder: [[-1, -1], [-1, 1], [0, 1], [1, 1], [1, -1]]
        case .quarterCylinder: [[-1, -1], [1, -1], [1, 1]]
        }
    }

    /// Returns a number of points that a side can have.
    ///
    /// - Parameter count: The number that is wanted.
    /// - Returns: The next odd number, from 3 to ``mostPoints``.
    static func pointCount(_ count: Int) -> Int { min(max(count, 3), mostPoints) | 1 }

    /// Returns evenly spread places.
    ///
    /// - Parameter count: How many.
    /// - Returns: The places from −1 to 1.
    private static func steps(_ count: Int) -> [Double] {
        (0..<count).map { Double($0 * 2) / Double(count - 1) - 1 }
    }
}
