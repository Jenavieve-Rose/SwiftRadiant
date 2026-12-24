// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import simd

extension ViewportNSView {
    // MARK: What is under the pointer

    /// Returns the view at a place in the window, and the place in the map there.
    ///
    /// - Parameter point: The place in the window, from the top left.
    /// - Returns: The view's position and the place, or `nil` between the views.
    func pointerPlace(at point: CGPoint) -> (index: Int, place: PointerPlace)? {
        guard let (index, frame) = state.view(at: point, in: bounds.size), !frame.isEmpty else { return nil }
        return pointerPlace(at: Self.place(of: point, in: frame), in: index, size: SIMD2(frame.width, frame.height))
            .map { (index, $0) }
    }

    /// Returns the nearest brush or patch under the pointer that belongs to no entity.
    ///
    /// - Parameters:
    ///   - pointer: The pointer's place.
    ///   - index: The view's position.
    /// - Returns: The brush, or `nil`.
    func looseBrush(under pointer: PointerPlace, in index: Int) -> MapDocument.ObjectID? {
        let document = scene.session.document
        return picks(under: pointer, in: index).first { pick in
            guard let owner = scene.shapes[pick.id]?.owner, owner != pick.id else { return false }
            return owner == document.world?.id
                || document.entities.contains { $0.id == owner && $0.isContainer }
        }?.id
    }

    /// Returns where something dropped goes.
    ///
    /// - Parameter pointer: The pointer's place.
    /// - Returns: The place, with the direction its wall faces. Where the 3D view shows no wall it is a little before
    ///   the viewer, and in a flat view as deep as what is selected.
    func dropPlace(under pointer: PointerPlace) -> (place: MapPoint, normal: SIMD3<Double>?) {
        switch pointer {
        case .solid(let ray):
            if let wall = wall(under: pointer) { return (wall.point, wall.normal) }
            return (ray.origin + ray.direction * 256, nil)
        case .flat(let axis, let point):
            var place = scene.selectionBox.isEmpty ? .zero : scene.selectionBox.center
            place[axis.across] = point.x
            place[axis.up] = point.y
            return (place, nil)
        }
    }

    /// Returns the pointer's place in the map.
    ///
    /// - Parameters:
    ///   - place: Its place in the view, from −1 to 1 to the right and up.
    ///   - index: The view's position.
    ///   - size: The view's size in points.
    /// - Returns: The place, or `nil` when the view has none.
    func pointerPlace(at place: SIMD2<Double>, in index: Int, size: SIMD2<Double>) -> PointerPlace? {
        if let axis = state.kinds[index].axis { return .flat(axis, state[axis].point(at: place, size: size)) }
        return state.camera.ray(through: place, aspect: size.x / size.y).map { .solid($0) }
    }

    /// Returns what lies under the pointer, the nearest first.
    ///
    /// - Parameters:
    ///   - pointer: The pointer's place.
    ///   - index: The view's position.
    /// - Returns: What can be selected there.
    func picks(under pointer: PointerPlace, in index: Int) -> [Pick] {
        switch pointer {
        case .flat(let axis, let point): scene.picks(at: point, in: axis, reach: Self.reach / state[axis].scale)
        case .solid(let ray): scene.picks(along: ray, helpers: state.showsHelpers)
        }
    }

    /// Returns the point where an object was grabbed.
    ///
    /// - Parameters:
    ///   - pick: The object.
    ///   - pointer: The pointer's place.
    /// - Returns: The point. In a flat view its depth is that of the object's middle.
    func point(of pick: Pick, under pointer: PointerPlace) -> MapPoint {
        switch pointer {
        case .solid(let ray): return ray.origin + ray.direction * pick.distance
        case .flat(let axis, let place):
            var point = scene.shapes[pick.id]?.box.center ?? .zero
            point[axis.across] = place.x
            point[axis.up] = place.y
            return point
        }
    }

    /// Returns `true` if an object is selected, by itself or with its entity; otherwise, `false`.
    ///
    /// - Parameter id: The object.
    /// - Returns: `true` if it is selected.
    func isSelected(_ id: MapDocument.ObjectID) -> Bool {
        let selection = scene.session.selection
        return selection.contains(id) || scene.shapes[id].map { selection.contains($0.owner) } == true
    }

    /// Returns the wall under the pointer in the 3D view, for a brush to be drawn on.
    ///
    /// - Parameter pointer: The pointer's place.
    /// - Returns: The point and the direction the wall faces, or `nil` when there is none.
    func wall(under pointer: PointerPlace) -> (point: MapPoint, normal: SIMD3<Double>)? {
        guard case .solid(let ray) = pointer else { return nil }
        for pick in scene.picks(along: ray, helpers: state.showsHelpers) {
            guard let index = pick.face, case .brush(let brush) = scene.shapes[pick.id]?.outline,
                let face = brush.faces.first(where: { $0.index == index })
            else { continue }
            return (ray.origin + ray.direction * pick.distance, face.plane.normal)
        }
        return nil
    }

    /// Returns what a brush drawn in a flat view fills along the axis the view looks along.
    ///
    /// - Parameter index: The view's position.
    /// - Returns: The selection's range, or 64 units from 0 when nothing is selected.
    func depth(in index: Int) -> ClosedRange<Double> {
        let box = scene.selectionBox
        guard let axis = state.kinds[index].axis, !box.isEmpty, box.size[axis.rawValue] >= 1 else { return 0...64 }
        return box.minimum[axis.rawValue]...box.maximum[axis.rawValue]
    }

    /// Selects the nearest of what lies under the pointer, or on a second click in the same place what is behind it.
    ///
    /// - Parameters:
    ///   - picks: What lies there, the nearest first.
    ///   - point: The place.
    ///   - adds: A Boolean value that indicates whether the rest stays selected.
    func select(_ picks: [Pick], at point: CGPoint, adds: Bool) {
        var ids: [MapDocument.ObjectID] = []
        for pick in picks where !ids.contains(pick.id) { ids.append(pick.id) }
        ids = scene.tools.clickable(ids, in: scene.shapes)
        var depth = 0
        // Once something else was done with the selection, a click begins with the nearest again.
        if !adds, let last = lastClick, isSelected(last.id), abs(last.point.x - point.x) < 3,
            abs(last.point.y - point.y) < 3, ids.count > 1
        {
            depth = (last.depth + 1) % ids.count
        }
        let target = ids.isEmpty ? nil : ClickTarget(point: point, id: ids[depth], depth: depth)
        lastClick = adds ? nil : target
        onSelect(target, adds)
    }
}
