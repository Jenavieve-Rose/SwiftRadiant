// SPDX-License-Identifier: GPL-2.0-or-later
import Observation
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import SwiftUI
import simd

/// The numbers over the views: how large the selection is, beside its edges.
///
/// The map's view fills this in as it draws, since only it follows the cameras. Nothing changes while the selection and
/// the cameras rest, so SwiftUI has nothing to do then.
@MainActor
@Observable
final class ViewLabels {
    /// One number.
    struct Label: Equatable, Identifiable {
        /// Its place among the labels.
        let id: Int

        /// The length in the map's units.
        let length: Double

        /// Its middle, from the window's top left.
        let place: CGPoint
    }

    /// The numbers to show.
    private(set) var labels: [Label] = []

    /// The gap between an edge and the middle of its number, in points.
    private static let gap = 16.0

    /// Works the labels out for the frame that is drawn next.
    ///
    /// - Parameters:
    ///   - box: The box around the selection, or an empty one.
    ///   - state: The views.
    ///   - size: The window's size in points.
    func update(box: MapBox, state: ViewState, size: CGSize) {
        var found: [Label] = []
        if !box.isEmpty {
            for (index, frame) in state.frames(in: size) where frame.width > 0 && frame.height > 0 {
                let edges =
                    if let axis = state.kinds[index].axis {
                        Self.edges(of: box, in: axis, camera: state[axis], size: SIMD2(frame.width, frame.height))
                    } else {
                        Self.edges(of: box, camera: state.camera, size: SIMD2(frame.width, frame.height))
                    }
                for (length, place) in edges where length > 0 {
                    let point = CGPoint(x: frame.minX + place.x, y: frame.minY + place.y)
                    guard frame.insetBy(dx: 12, dy: 10).contains(point) else { continue }
                    found.append(Label(id: found.count, length: length, place: point))
                }
            }
        }
        if labels != found { labels = found }
    }

    /// Finds the numbers of a flat view: the width below the box, and the height to its right.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - axis: The view.
    ///   - camera: Its viewer.
    ///   - size: The view's size in points.
    /// - Returns: The lengths, and their places from the view's top left.
    private static func edges(
        of box: MapBox, in axis: FlatAxis, camera: FlatCamera, size: SIMD2<Double>
    ) -> [(length: Double, place: SIMD2<Double>)] {
        let low = points(camera.place(of: axis.flatten(box.minimum), size: size), size)
        let high = points(camera.place(of: axis.flatten(box.maximum), size: size), size)
        return [
            (box.size[axis.across], SIMD2((low.x + high.x) / 2, low.y + gap)),
            (box.size[axis.up], SIMD2(high.x + gap + 6, (low.y + high.y) / 2)),
        ]
    }

    /// Finds the numbers of the 3D view: one for each direction, at the lowest edge that has room beside it or, for
    /// the height, the one furthest to the right.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - camera: The viewer.
    ///   - size: The view's size in points.
    /// - Returns: The lengths, and their places from the view's top left. There are none when the box reaches behind the
    ///   viewer.
    private static func edges(
        of box: MapBox, camera: PerspectiveCamera, size: SIMD2<Double>
    ) -> [(length: Double, place: SIMD2<Double>)] {
        let aspect = size.x / size.y
        let corners = box.corners.compactMap { camera.place(of: $0, aspect: aspect).map { points($0, size) } }
        guard corners.count == 8 else { return [] }
        let middle = corners.reduce(.zero, +) / 8
        return (0..<3).compactMap { axis in
            // The four edges along the axis run from a corner without the axis's bit to the one with it.
            let ends = (0..<8).filter { $0 & (1 << axis) == 0 }
            var edges = ends.map { (from: corners[$0], to: corners[$0 | (1 << axis)]) }
            edges.sort { first, second in
                let (one, other) = (first.from + first.to, second.from + second.to)
                return axis == 2 ? one.x > other.x : one.y > other.y
            }
            // An edge that runs away from the viewer has no side outside the box to put its number on.
            let places = edges.lazy.map { place(beside: $0.from, $0.to, away: middle) }
            return places.first { !isInside($0, of: corners) }.map { (box.size[axis], $0) }
        }
    }

    /// Returns the place for a number beside an edge.
    ///
    /// - Parameters:
    ///   - from: One end of the edge.
    ///   - to: The other.
    ///   - middle: The point to stay away from.
    /// - Returns: The place, at right angles from the middle of the edge.
    private static func place(
        beside from: SIMD2<Double>, _ to: SIMD2<Double>, away middle: SIMD2<Double>
    ) -> SIMD2<Double> {
        let (center, along) = ((from + to) / 2, to - from)
        let length = simd_length(along)
        guard length > 0 else { return center + SIMD2(0, gap) }
        let normal = SIMD2(-along.y, along.x) / length
        return center + (simd_dot(normal, center - middle) < 0 ? -normal : normal) * gap
    }

    /// Returns `true` if a place is inside the outline of some points; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - place: The place.
    ///   - points: The points.
    /// - Returns: `true` if no direction from the place has every point on one side.
    private static func isInside(_ place: SIMD2<Double>, of points: [SIMD2<Double>]) -> Bool {
        let angles = points.map { atan2($0.y - place.y, $0.x - place.x) }.sorted()
        guard let first = angles.first, let last = angles.last else { return false }
        let gaps = zip(angles, angles.dropFirst()).map { $1 - $0 } + [first + 2 * .pi - last]
        return (gaps.max() ?? 0) < .pi
    }

    /// Turns a place in a view into points from its top left.
    ///
    /// - Parameters:
    ///   - place: The place, from −1 to 1 to the right and up.
    ///   - size: The view's size in points.
    /// - Returns: The points to the right and down.
    private static func points(_ place: SIMD2<Double>, _ size: SIMD2<Double>) -> SIMD2<Double> {
        SIMD2(place.x + 1, 1 - place.y) * size / 2
    }
}

/// Shows ``ViewLabels`` over the map.
struct ViewLabelsView: View {
    /// The numbers.
    let labels: ViewLabels

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(labels.labels) { label in
                Text(label.length.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)))
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.72), in: .capsule)
                    .fixedSize()
                    .position(label.place)
            }
        }
        .allowsHitTesting(false)
        // The pill at the bottom says the size in one piece.
        .accessibilityHidden(true)
    }
}
