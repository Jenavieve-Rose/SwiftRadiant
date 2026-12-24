// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantMap

/// A box, seen along the axis that a form goes through it.
///
/// ``BrushForm`` and ``PatchForm`` lay out their shapes in a square from −1 to 1, and this puts them in the map.
///
/// ```swift
/// let frame = BoxFrame(box, along: .y)
/// frame.point([0, 1], -1)  // the middle of the upper edge, at the box's near side
/// ```
struct BoxFrame {
    /// The box's middle.
    private let center: MapPoint

    /// Half the box's size, to the right, up, and along the axis.
    let half: SIMD3<Double>

    /// The axes to the right, up, and along.
    private let axes: SIMD3<Int>

    /// The direction in which a round outline that runs counterclockwise is extruded to face outward: 1 along the axis,
    /// or −1 against it.
    let outward: Double

    /// Looks at a box.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - axis: The axis to look along. Up is the map's up, unless it is that axis.
    init(_ box: MapBox, along axis: MapAxis) {
        axes =
            switch axis {
            case .x: [1, 2, 0]
            case .y: [0, 2, 1]
            case .z: [0, 1, 2]
            }
        // To the right, up and along y make a left hand, and the other two a right one.
        outward = axis == .y ? -1 : 1
        center = box.center
        half = SIMD3(box.size[axes.x], box.size[axes.y], box.size[axes.z]) / 2
    }

    /// Returns a point of the box.
    ///
    /// - Parameters:
    ///   - place: Its place to the right and up, from −1 to 1.
    ///   - depth: Its place along the axis, from −1 to 1.
    /// - Returns: The point in the map.
    func point(_ place: SIMD2<Double>, _ depth: Double) -> MapPoint {
        var point = center
        point[axes.x] += place.x * half.x
        point[axes.y] += place.y * half.y
        point[axes.z] += depth * half.z
        return point
    }

    /// Returns the corners of an outline that goes all the way through the box.
    ///
    /// - Parameter outline: The outline.
    /// - Returns: The corners at both ends.
    func prism(_ outline: [SIMD2<Double>]) -> [MapPoint] {
        outline.map { point($0, -1) } + outline.map { point($0, 1) }
    }
}
