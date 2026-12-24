// SPDX-License-Identifier: GPL-2.0-or-later
import Observation
import RadiantEditor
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

    /// What can be dragged on the selection's box.
    enum HandleKind {
        /// Nothing.
        case none

        /// Its sides.
        case sides

        /// Its sides and corners.
        case corners

        /// Rings around it.
        case rings
    }

    /// A ring around the selection, to turn it with.
    struct Ring: Equatable, Identifiable {
        /// Its place among the rings.
        let id: Int

        /// The position of the view it is in.
        let view: Int

        /// The axis it goes around.
        let axis: MapAxis

        /// Its outline, from the window's top left.
        ///
        /// The last point is the first.
        let points: [CGPoint]
    }

    /// A point of the cut that is being laid out.
    struct ClipPoint: Equatable, Identifiable {
        /// Its place among all that are shown.
        let id: Int

        /// The position of the view it is in.
        let view: Int

        /// Its position in the cut.
        let index: Int

        /// Its middle, from the window's top left.
        let place: CGPoint
    }

    /// A handle on a side or a corner of the selection's box, to pull it with.
    struct Handle: Equatable, Identifiable {
        /// Its place among the handles.
        let id: Int

        /// The position of the view it is in.
        let view: Int

        /// Which side or corner: −1 or 1 along each axis it moves along, and 0 along the others.
        let toward: SIMD3<Double>

        /// Its middle, from the window's top left.
        let place: CGPoint

        /// The axis a side moves along, or a corner's first.
        var axis: MapAxis { MapAxis.allCases.first { toward[$0.rawValue] != 0 } ?? .x }

        /// Whether a side is the one with the larger coordinate.
        var isHigh: Bool { toward[axis.rawValue] > 0 }
    }

    /// The rings to show.
    private(set) var rings: [Ring] = []

    /// The points of the cut to show.
    private(set) var clipPoints: [ClipPoint] = []

    /// The corners or edges to show, which can be taken hold of.
    var corners: [CornerDot] = []

    /// The lines between the points of curves, from the window's top left.
    var nets: [[CGPoint]] = []

    /// The numbers to show.
    private(set) var labels: [Label] = []

    /// The places of the walls whose texture slid, from the window's top left.
    private(set) var marks: [CGPoint] = []

    /// The handles to show.
    private(set) var handles: [Handle] = []

    /// How far from a handle's middle a press still takes it, in points.
    private static let handleReach = 10.0

    /// How far from a ring a press still takes it, in points.
    private static let ringReach = 8.0

    /// The room that a number needs, in points.
    private static let room = CGSize(width: 48, height: 22)

    /// Works the labels out for the frame that is drawn next.
    ///
    /// - Parameters:
    ///   - box: The box around the selection, or an empty one.
    ///   - state: The views.
    ///   - size: The window's size in points.
    ///   - kind: What can be dragged on the box.
    ///   - ringBox: The box that rings go around: the one before the drag while a ring turns.
    ///   - ringAxes: The axes that rings can go around.
    func update(
        box: MapBox, state: ViewState, size: CGSize, kind: HandleKind, ringBox: MapBox? = nil,
        ringAxes: [MapAxis] = MapAxis.allCases
    ) {
        let hasSides = (kind == .sides || kind == .corners) && !box.isEmpty
        let handles = hasSides ? Self.handles(of: box, state: state, size: size, hasCorners: kind == .corners) : []
        let around = ringBox ?? box
        let hasRings = kind == .rings && !around.isEmpty
        let rings =
            hasRings
            ? Self.rings(around: around, state: state, size: size).filter { ringAxes.contains($0.axis) } : []
        if self.rings != rings { self.rings = rings }
        if self.handles != handles { self.handles = handles }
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
                    // On something small the numbers would lie on each other. All of them are at the window's bottom.
                    let isCovered = found.contains {
                        abs($0.place.x - point.x) < Self.room.width && abs($0.place.y - point.y) < Self.room.height
                    }
                    if !isCovered { found.append(Label(id: found.count, length: length, place: point)) }
                }
            }
        }
        if labels != found { labels = found }
    }

    /// Works out where to mark points of the map.
    ///
    /// - Parameters:
    ///   - points: The points.
    ///   - state: The views.
    ///   - size: The window's size in points.
    func mark(_ points: [MapPoint], state: ViewState, size: CGSize) {
        var found: [CGPoint] = []
        for (index, frame) in state.frames(in: size) where !points.isEmpty && frame.width > 0 && frame.height > 0 {
            let extent = SIMD2<Double>(frame.width, frame.height)
            for point in points {
                let place =
                    if let view = state.kinds[index].axis {
                        state[view].place(of: view.flatten(point), size: extent) as SIMD2<Double>?
                    } else {
                        state.camera.place(of: point, aspect: extent.x / extent.y)
                    }
                guard let spot = place.map({ Self.points($0, extent) }) else { continue }
                let mark = CGPoint(x: frame.minX + spot.x, y: frame.minY + spot.y)
                if frame.contains(mark) { found.append(mark) }
            }
        }
        if marks != found { marks = found }
    }

    /// Works out where to show the points of a cut.
    ///
    /// - Parameters:
    ///   - points: The points.
    ///   - state: The views.
    ///   - size: The window's size in points.
    func showClip(_ points: [MapPoint], state: ViewState, size: CGSize) {
        var found: [ClipPoint] = []
        for (view, frame) in state.frames(in: size) where !points.isEmpty && frame.width > 0 && frame.height > 0 {
            for (index, point) in points.enumerated() {
                guard let place = Self.place(of: point, in: view, frame: frame, state: state), frame.contains(place)
                else { continue }
                found.append(ClipPoint(id: found.count, view: view, index: index, place: place))
            }
        }
        if clipPoints != found { clipPoints = found }
    }

    /// Returns the point of a cut at a place.
    ///
    /// - Parameter point: The place, from the window's top left.
    /// - Returns: The nearest point there, or `nil`.
    func clipPoint(at point: CGPoint) -> ClipPoint? {
        let near = clipPoints.map { (found: $0, distance: hypot($0.place.x - point.x, $0.place.y - point.y)) }
        return near.filter { $0.distance <= Self.handleReach }.min { $0.distance < $1.distance }?.found
    }

    /// Returns the ring at a place, the nearest if there are several.
    ///
    /// - Parameter point: The place, from the window's top left.
    /// - Returns: The ring, or `nil`.
    func ring(at point: CGPoint) -> Ring? {
        let spot = SIMD2<Double>(point.x, point.y)
        let near = rings.map { ring in
            let line = ring.points.map { SIMD2<Double>($0.x, $0.y) }
            let distances = zip(line, line.dropFirst()).map { from, to in
                let way = to - from
                let length = simd_length_squared(way)
                let part = length > 0 ? min(1, max(0, simd_dot(spot - from, way) / length)) : 0
                return simd_distance(spot, from + way * part)
            }
            return (ring: ring, distance: distances.min() ?? .infinity)
        }
        return near.filter { $0.distance <= Self.ringReach }.min { $0.distance < $1.distance }?.ring
    }

    /// Returns the handle at a place, the nearest if there are several.
    ///
    /// - Parameter point: The place, from the window's top left.
    /// - Returns: The handle, or `nil`.
    func handle(at point: CGPoint) -> Handle? {
        let near = handles.map { (handle: $0, distance: hypot($0.place.x - point.x, $0.place.y - point.y)) }
        return near.filter { $0.distance <= Self.handleReach }.min { $0.distance < $1.distance }?.handle
    }
}
