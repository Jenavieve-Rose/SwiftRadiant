// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantGeometry
import RadiantMap

/// Following a leak.
extension MapWindowModel {
    /// Puts the viewer at the entity that the outside reaches.
    func goToLeak() { look(atLeakPoint: 0) }

    /// Walks along the trail.
    ///
    /// - Parameter steps: How many points to go on, or back when negative. It ends at the ends of the trail.
    func goToLeakPoint(_ steps: Int) {
        guard let current = map?.scene.leakPoint else { return goToLeak() }
        look(atLeakPoint: current + steps)
    }

    /// Puts the viewer at a point of the trail, looking along it.
    ///
    /// - Parameter index: The point's position.
    private func look(atLeakPoint index: Int) {
        guard let scene = map?.scene, let points = scene.leak?.points, !points.isEmpty else { return }
        panels.finishEditing()
        let index = min(max(index, 0), points.count - 1)
        scene.leakPoint = index
        // The last point has none after it, so the viewer goes on looking the same way.
        let start = min(index, max(0, points.count - 2))
        state.stand(at: points[index], facing: points[min(start + 1, points.count - 1)] - points[start])
        viewport?.wake()
    }
}
