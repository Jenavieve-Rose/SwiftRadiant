// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import RadiantEditor
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import simd

extension ViewLabels {
    /// A corner or an edge in one of the views.
    struct CornerDot: Equatable {
        /// The position of the view.
        let view: Int

        /// The corner or edge.
        let handle: CornerHandle

        /// Its middle, from the window's top left.
        let place: CGPoint

        /// How far it is from the viewer of the 3D view, and 0 in a flat view.
        let depth: Double

        /// Whether it moves with the next drag.
        let isChosen: Bool
    }

    /// How far from the middle of a dot a press still takes it, in points.
    private static let cornerReach = 9.0

    /// Works out where to show corners or edges.
    ///
    /// - Parameters:
    ///   - handles: The corners or edges.
    ///   - chosen: Those that move with the next drag.
    ///   - state: The views.
    ///   - size: The window's size in points.
    func showCorners(_ handles: [CornerHandle], chosen: Set<CornerHandle>, state: ViewState, size: CGSize) {
        var found: [CornerDot] = []
        for (view, frame) in state.frames(in: size) where !handles.isEmpty && frame.width > 0 && frame.height > 0 {
            let isFlat = state.kinds[view].axis != nil
            for handle in handles {
                guard let place = Self.place(of: handle.place, in: view, frame: frame, state: state),
                    frame.contains(place)
                else { continue }
                found.append(
                    CornerDot(
                        view: view, handle: handle, place: place,
                        depth: isFlat ? 0 : simd_distance(handle.place, state.camera.position),
                        isChosen: chosen.contains(handle)))
            }
        }
        if corners != found { corners = found }
    }

    /// Works out where to show the lines between the points of curves.
    ///
    /// - Parameters:
    ///   - lines: The points of each line.
    ///   - state: The views.
    ///   - size: The window's size in points.
    func showNets(_ lines: [[MapPoint]], state: ViewState, size: CGSize) {
        var found: [[CGPoint]] = []
        for (view, frame) in state.frames(in: size) where !lines.isEmpty && frame.width > 0 && frame.height > 0 {
            for line in lines {
                let places = line.map { Self.place(of: $0, in: view, frame: frame, state: state) }
                // A line that leaves the view would be drawn over the one beside it.
                for case (let from?, let to?) in zip(places, places.dropFirst())
                where frame.contains(from) && frame.contains(to) { found.append([from, to]) }
            }
        }
        if nets != found { nets = found }
    }

    /// Returns the corners or edges at a place.
    ///
    /// In a flat view corners behind each other are at one place, and are taken together. In the 3D view the nearest one
    /// is taken.
    ///
    /// - Parameters:
    ///   - point: The place, from the window's top left.
    ///   - view: The position of the view it is in.
    /// - Returns: The corners or edges, or none.
    func corners(at point: CGPoint, in view: Int) -> [CornerHandle] {
        let near = corners.filter { $0.view == view }.map { dot in
            (dot: dot, distance: hypot(dot.place.x - point.x, dot.place.y - point.y))
        }.filter { $0.distance <= Self.cornerReach }
        guard let best = near.min(by: { $0.distance < $1.distance }) else { return [] }
        let same = near.filter { abs($0.distance - best.distance) < 1 }.map(\.dot).filter { dot in
            hypot(dot.place.x - best.dot.place.x, dot.place.y - best.dot.place.y) < 1
        }
        guard best.dot.depth > 0 else { return same.map(\.handle) }
        return same.min { $0.depth < $1.depth }.map { [$0.handle] } ?? []
    }
}
