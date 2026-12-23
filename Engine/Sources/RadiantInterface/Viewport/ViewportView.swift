// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// The map, over the whole window.
struct ViewportView: NSViewRepresentable {
    /// The window's model.
    let model: MapWindowModel

    /// The map as it is drawn.
    let scene: MapScene

    func makeNSView(context: Context) -> ViewportNSView {
        let view = ViewportNSView(scene: scene, state: model.state, labels: model.labels) { [weak model] target, adds in
            model?.select(target, adds: adds)
        }
        view.onTab = { [weak model] in model?.panels.toggleAll() }
        view.onSelectAll = { [weak model] in model?.map?.session.selectAll() }
        view.onFocus = { [weak model] in model?.panels.finishEditing() }
        view.draggedItem = { [weak model] in model?.panels.dragged }
        view.onDrop = { [weak model] in model?.panels.choose($0) }
        view.registerForDraggedTypes([.string])
        view.onPasteProblem = { [weak model] in model?.pasteProblem = $0 }
        model.viewport = view
        return view
    }

    func updateNSView(_ view: ViewportNSView, context: Context) {
        // Reading what the views show makes SwiftUI call this again when it changes.
        let state = model.state
        _ = (state.arrangement, state.kinds, state.active, state.faceStyle, state.gridStep, state.showsHelpers)
        _ = (state.showsGrid, scene.tools.tool)
        view.wake()
    }
}
