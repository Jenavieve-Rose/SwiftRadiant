// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantMap

/// The commands for layers, and the names of layers and groups.
extension EditorTools {
    /// Adds an empty layer.
    ///
    /// - Returns: The layer.
    @discardableResult
    public func addLayer() -> MapDocument.ObjectID? {
        cancel()
        var layer: MapDocument.ObjectID?
        try? session.edit("New Layer") { document throws(MapEditError) in
            layer = try document.addLayer(named: Self.freeName("Layer", among: document.layers.map(\.name)))
        }
        return layer
    }

    /// Moves what is selected to a layer.
    ///
    /// Groups that are selected as wholes go with it. Anything else that is in a group leaves it.
    ///
    /// - Parameter layer: The layer. In a hidden or locked one nothing stays selected.
    public func moveSelection(toLayer layer: MapDocument.ObjectID) {
        cancel()
        let chosen = units.folded(session.selection)
        guard !chosen.isEmpty else { return }
        try? session.edit("Move to Layer") { document throws(MapEditError) in
            try document.move(chosen, toLayer: layer)
        }
    }

    /// Adds a layer and moves what is selected there, in one undo step.
    ///
    /// - Returns: The layer, or `nil` when nothing is selected.
    @discardableResult
    public func moveSelectionToNewLayer() -> MapDocument.ObjectID? {
        cancel()
        let chosen = units.folded(session.selection)
        guard !chosen.isEmpty else { return nil }
        var layer: MapDocument.ObjectID?
        try? session.edit("Move to Layer") { document throws(MapEditError) in
            let name = Self.freeName("Layer", among: document.layers.map(\.name))
            let new = try document.addLayer(named: name)
            try document.move(chosen, toLayer: new)
            layer = new
        }
        return layer
    }

    /// Renames a layer or a group.
    ///
    /// - Parameters:
    ///   - container: The layer or the group. The default layer has no name of its own.
    ///   - name: The name. Double quotes, which a map can't hold, become single ones.
    /// - Returns: `false` for a name that is empty or that a map can't hold. Nothing changes then.
    @discardableResult
    public func rename(_ container: MapDocument.ObjectID, to name: String) -> Bool {
        let name = name.replacing("\"", with: "'").trimmingSpace
        guard !name.isEmpty else { return false }
        let group = session.document.groups.first { $0.id == container }
        guard let old = group?.name ?? session.document.layers.first(where: { $0.id == container })?.name else {
            return false
        }
        guard name != old else { return true }
        cancel()
        do {
            try session.edit(group == nil ? "Rename Layer" : "Rename Group") { document throws(MapEditError) in
                try document.rename(container, to: name)
            }
            return true
        } catch {
            return false
        }
    }

    /// Removes a layer.
    ///
    /// What is in it goes to the default layer.
    ///
    /// - Parameter layer: The layer. The default one stays.
    public func removeLayer(_ layer: MapDocument.ObjectID) {
        cancel()
        guard layer != session.document.world?.id else { return }
        try? session.edit("Delete Layer") { document throws(MapEditError) in try document.dissolve(layer) }
    }
}

extension String {
    /// The text without the space around it.
    fileprivate var trimmingSpace: String {
        let start = drop(while: \.isWhitespace)
        guard let end = start.lastIndex(where: { !$0.isWhitespace }) else { return "" }
        return String(start[...end])
    }
}
