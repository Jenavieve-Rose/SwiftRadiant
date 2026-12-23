// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantMap

/// The Selection menu's commands.
extension EditorSession {
    /// Selects everything that isn't hidden or locked.
    public func selectAll() {
        guard let world = document.world else { return }
        let loose = document.entities.filter { $0.id == world.id || $0.isContainer }.flatMap(\.primitives)
        let entities = document.entities.filter { $0.id != world.id && !$0.isContainer }
        selection = Set(loose.map(\.id)).union(entities.map(\.id))
    }

    /// Hides or locks the layers of what is selected, in one undo step.
    ///
    /// - Parameter hides: `true` to hide them, or `false` to lock them.
    public func closeLayers(hides: Bool) {
        let layers = Set(selection.compactMap { document.layer(of: $0) })
        guard !layers.isEmpty else { return }
        // The layers are in the map, so this can't fail.
        try? edit(hides ? "Hide Layer" : "Lock Layer") { document throws(MapEditError) in
            for layer in layers {
                if hides {
                    try document.setHidden(true, layer: layer)
                } else {
                    try document.setLocked(true, layer: layer)
                }
            }
        }
    }

    /// Shows and unlocks every layer, in one undo step.
    public func openLayers() {
        let closed = document.layers.filter { $0.isHidden || $0.isLocked }
        guard !closed.isEmpty else { return }
        try? edit("Show All Layers") { document throws(MapEditError) in
            for layer in closed {
                if layer.isHidden { try document.setHidden(false, layer: layer.id) }
                if layer.isLocked { try document.setLocked(false, layer: layer.id) }
            }
        }
    }

    /// Hides or shows one layer, in one step.
    ///
    /// - Parameters:
    ///   - isHidden: Whether to hide it.
    ///   - layer: The layer. One that isn't in the map changes nothing.
    public func setHidden(_ isHidden: Bool, layer: MapDocument.ObjectID) {
        try? edit(isHidden ? "Hide Layer" : "Show Layer") { document throws(MapEditError) in
            try document.setHidden(isHidden, layer: layer)
        }
    }

    /// Locks or unlocks one layer, in one step.
    ///
    /// - Parameters:
    ///   - isLocked: Whether to lock it.
    ///   - layer: The layer. One that isn't in the map changes nothing.
    public func setLocked(_ isLocked: Bool, layer: MapDocument.ObjectID) {
        try? edit(isLocked ? "Lock Layer" : "Unlock Layer") { document throws(MapEditError) in
            try document.setLocked(isLocked, layer: layer)
        }
    }
}
