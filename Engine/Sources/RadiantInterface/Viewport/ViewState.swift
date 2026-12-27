// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import Observation
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import simd

/// What the views of a window show: their arrangement, their sides, and where each looks.
///
/// The cameras aren't observed. They change on every frame while someone flies, and only the renderer needs them.
@MainActor
@Observable
final class ViewState {
    /// The grid's steps, in the map's units.
    static let gridSteps = [1, 2, 4, 8, 16, 32, 64, 128, 256]

    /// How many views there are.
    var arrangement = ViewArrangement.one

    /// The sides of the four views.
    ///
    /// The one view shows that of ``active``.
    var kinds: [ViewKind] = [.perspective, .top, .front, .side]

    /// The view that was used last.
    var active = 0

    /// How the 3D view draws faces.
    var faceStyle = FaceStyle.textured

    /// The grid's step in the map's units, one of ``gridSteps``.
    var gridStep = 16

    /// Whether the flat views show the grid.
    var showsGrid = true

    /// Whether the 3D view shows triggers, clip brushes and the like, which the game doesn't.
    var showsHelpers = false

    /// The viewer of the 3D view.
    @ObservationIgnored var camera = PerspectiveCamera()

    /// The viewers of the flat views.
    @ObservationIgnored var flatCameras: [FlatAxis: FlatCamera] = [:]

    /// The positions in ``kinds`` of the views that are shown.
    var shown: [Int] { arrangement == .four ? Array(kinds.indices) : [active] }

    /// Returns each view that is shown with its place.
    ///
    /// - Parameter size: The window's size in points.
    /// - Returns: The views' positions in ``kinds``, and their frames from the top left.
    func frames(in size: CGSize) -> [(index: Int, frame: CGRect)] {
        zip(shown, arrangement.frames(in: size)).map { (index: $0, frame: $1) }
    }

    /// Returns the view at a place in the window.
    ///
    /// - Parameters:
    ///   - point: The place from the top left.
    ///   - size: The window's size in points.
    /// - Returns: The view's position in ``kinds`` and its frame, or `nil` on the line between two.
    func view(at point: CGPoint, in size: CGSize) -> (index: Int, frame: CGRect)? {
        frames(in: size).first { $0.frame.contains(point) }
    }

    /// Returns the camera of a flat view.
    ///
    /// - Parameter axis: The view.
    subscript(axis: FlatAxis) -> FlatCamera {
        get { flatCameras[axis] ?? FlatCamera() }
        set { flatCameras[axis] = newValue }
    }

    /// Describes the views for the renderer.
    ///
    /// - Parameter size: The window's size in points.
    /// - Returns: The views.
    func descriptions(in size: CGSize) -> [ViewDescription] {
        frames(in: size).map { index, frame in
            let content: ViewDescription.Content =
                if let axis = kinds[index].axis {
                    .flat(self[axis], axis, gridStep: Double(gridStep))
                } else {
                    .solid(camera, faceStyle)
                }
            var view = ViewDescription(
                content: content, origin: SIMD2(frame.minX, frame.minY), size: SIMD2(frame.width, frame.height))
            view.showsHelpers = showsHelpers
            view.showsGrid = showsGrid
            return view
        }
    }

    /// Makes every view that is shown look at a box.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - size: The window's size in points.
    func look(at box: MapBox, in size: CGSize) {
        guard !box.isEmpty else { return }
        let views = frames(in: size)
        let aspect = views.first { kinds[$0.index] == .perspective }.map { $0.frame.width / max(1, $0.frame.height) }
        camera = camera.looking(at: box, aspect: aspect ?? 1)
        for axis in FlatAxis.allCases {
            let frame = views.first { kinds[$0.index].axis == axis }?.frame ?? CGRect(origin: .zero, size: size)
            self[axis] = self[axis].looking(at: box, in: axis, size: SIMD2(frame.width, frame.height))
        }
    }

    /// Puts the viewer at a place, and the place into the middle of the flat views.
    ///
    /// - Parameters:
    ///   - place: The place.
    ///   - direction: Where to look, of any length. Without one the viewer looks where they did.
    func stand(at place: MapPoint, facing direction: SIMD3<Double>) {
        camera.position = place
        let run = hypot(direction.x, direction.y)
        if run > 0.001 { camera.yaw = atan2(direction.y, direction.x) * 180 / .pi }
        if run > 0.001 || abs(direction.z) > 0.001 { camera.pitch = atan2(direction.z, run) * 180 / .pi }
        for axis in FlatAxis.allCases { self[axis].center = axis.flatten(place) }
    }

    /// Whether there are four views, and not one.
    var hasFourViews: Bool {
        get { arrangement == .four }
        set { arrangement = newValue ? .four : .one }
    }

    /// The axis that the view that was used last looks along, or `nil` for the 3D view.
    var viewAxis: MapAxis? { kinds[active].axis.flatMap { MapAxis(rawValue: $0.rawValue) } }

    /// Returns the axis that a flip turns around, as the view that was used last shows it.
    ///
    /// - Parameter isVertical: Whether up and down change places, and not left and right.
    /// - Returns: The axis. In the 3D view it is the one that runs across it most.
    func flipAxis(isVertical: Bool) -> MapAxis {
        if let view = kinds[active].axis { return MapAxis(rawValue: isVertical ? view.up : view.across) ?? .x }
        if isVertical { return .z }
        let radians = camera.yaw * .pi / 180
        return abs(sin(radians)) > abs(cos(radians)) ? .x : .y
    }

    /// Changes the grid's step.
    ///
    /// - Parameter change: How many steps larger, or smaller if negative.
    func changeGrid(by change: Int) {
        guard let index = Self.gridSteps.firstIndex(of: gridStep) else { return }
        gridStep = Self.gridSteps[min(Self.gridSteps.count - 1, max(0, index + change))]
    }

    /// Whether the grid can be made finer.
    var hasSmallerGrid: Bool { gridStep != Self.gridSteps.first }

    /// Whether the grid can be made coarser.
    var hasLargerGrid: Bool { gridStep != Self.gridSteps.last }
}
