// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantGeometry

extension ViewportNSView {
    /// Takes a point of a cut, or puts down a new one.
    ///
    /// - Parameters:
    ///   - pointer: The pointer's place in the map.
    ///   - point: Its place in the window.
    ///   - index: The view's position.
    func pressClip(at pointer: PointerPlace, point: CGPoint, in index: Int) {
        toolView = index
        if let old = labels.clipPoint(at: point), old.view == index, old.index < scene.tools.clipPoints.count {
            clipDrag = (old.index, point, false)
            return
        }
        let (wall, level) = (wall(under: pointer), clipLevel(in: index))
        scene.tools.addClipPoint(at: pointer, on: wall, level: level, grid: state.gridStep)
        clipDrag = (scene.tools.clipPoints.count - 1, point, scene.tools.clipPoints.count == 1)
        wake()
    }

    /// Goes on with the drag of a cut's point.
    ///
    /// - Parameter event: The event.
    func dragClip(with event: NSEvent) {
        guard let toolView, var drag = clipDrag, let pointer = pointerPlace(of: event, in: toolView) else { return }
        let (tools, grid, level) = (scene.tools, state.gridStep, clipLevel(in: toolView))
        if drag.isNew {
            let point = point(of: event)
            guard hypot(point.x - drag.start.x, point.y - drag.start.y) >= Self.dragDistance else { return }
            tools.addClipPoint(at: pointer, on: wall(under: pointer), level: level, grid: grid)
            drag = (tools.clipPoints.count - 1, drag.start, false)
            clipDrag = drag
        }
        waitingStep = { [weak self] in
            tools.moveClipPoint(drag.index, to: pointer, on: self?.wall(under: pointer), level: level, grid: grid)
        }
        wake()
    }

    /// Returns where a cut's points lie along the axis that a flat view looks along: in the middle of the selection.
    ///
    /// - Parameter index: The view's position.
    /// - Returns: The place, in whole units.
    private func clipLevel(in index: Int) -> Double {
        guard let axis = state.kinds[index].axis, !scene.selectionBox.isEmpty else { return 0 }
        return scene.selectionBox.center[axis.rawValue].rounded()
    }
}
