// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import RadiantEditor
import RadiantEntities
import RadiantGeometry
import RadiantRenderer

/// Entities and models that are dragged from the browser into the map.
extension ViewportNSView {
    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { operation(of: sender) }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { operation(of: sender) }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let item = item(of: sender), drop(item, at: convert(sender.draggingLocation, from: nil)) else {
            return false
        }
        onDrop(item)
        return true
    }

    /// Returns what a drag would do.
    ///
    /// - Parameter sender: The drag.
    /// - Returns: A copy, or nothing for a drag from elsewhere.
    private func operation(of sender: any NSDraggingInfo) -> NSDragOperation { item(of: sender) == nil ? [] : .copy }

    /// Returns what is dragged, when it comes from this window's browser.
    ///
    /// - Parameter sender: The drag.
    /// - Returns: The entity or the model, or `nil`.
    private func item(of sender: any NSDraggingInfo) -> BrowserItem? {
        guard let item = draggedItem(), sender.draggingPasteboard.string(forType: .string) == item.name else {
            return nil
        }
        return item
    }

    /// Puts an entity or a model where the pointer is.
    ///
    /// On a wall or a floor in the 3D view it stands against it. An entity made of brushes takes the brush under the
    /// pointer, and with it all that is selected if the brush is.
    ///
    /// - Parameters:
    ///   - item: The entity or the model.
    ///   - point: The place in the window, from the top left.
    /// - Returns: `false` when there is no place for it.
    func drop(_ item: BrowserItem, at point: CGPoint) -> Bool {
        guard let kind = scene.kind(of: item), let (index, pointer) = pointerPlace(at: point) else { return false }
        if state.active != index { state.active = index }
        unsafe window?.makeFirstResponder(self)
        guard kind.shape != .brush else {
            guard let brush = looseBrush(under: pointer, in: index) else { return false }
            if !scene.session.selection.contains(brush) { scene.session.selection = [brush] }
            scene.tools.makeEntity(kind)
            wake()
            return true
        }
        let (place, normal) = dropPlace(under: pointer)
        Task { [scene, grid = state.gridStep] in
            await scene.add(item, at: place, against: normal, grid: grid)
            wake()
        }
        return true
    }
}
