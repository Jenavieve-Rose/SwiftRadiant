// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantMap
import SwiftUI

/// The commands for groups and layers, in the Selection menu.
struct GroupCommands: View {
    /// The map's tools.
    let tools: EditorTools

    /// What the panels show.
    let panels: PanelState

    var body: some View {
        let container = panels.container(of: tools)
        Button("Group", systemImage: "square.stack.3d.up") { change { tools.groupSelection() } }
            .keyboardShortcut("g")
            .disabled(!tools.canGroup)
        Button("Ungroup") { change { tools.ungroupSelection() } }
            .keyboardShortcut("g", modifiers: [.command, .shift])
            .disabled(!tools.canUngroup)
        Divider()
        NewLayerButton(tools: tools, panels: panels)
        LayerMenu(tools: tools, panels: panels).disabled(tools.session.settledSelection.isEmpty)
        Button(container.map { "Rename “\($0.name)”" } ?? "Rename") {
            if let container { panels.startRenaming(container.id, in: tools.session) }
        }
        .disabled(container == nil)
        Button(container.flatMap { $0.isLayer ? "Delete Layer “\($0.name)”" : nil } ?? "Delete Layer") {
            if let container { change { tools.removeLayer(container.id) } }
        }
        .disabled(container?.isLayer != true)
    }

    /// Does something, after a value that is being typed went to what is selected now.
    ///
    /// - Parameter command: What to do.
    private func change(_ command: () -> Void) {
        panels.finishEditing()
        command()
    }
}

/// Adds a layer, whose name can be typed at once.
struct NewLayerButton: View {
    /// The map's tools.
    let tools: EditorTools

    /// What the panels show.
    let panels: PanelState

    var body: some View {
        Button("New Layer", systemImage: "plus") {
            panels.finishEditing()
            if let layer = tools.addLayer() { panels.startRenaming(layer, in: tools.session) }
        }
    }
}

/// The layers that the selection can move to.
struct LayerMenu: View {
    /// The map's tools.
    let tools: EditorTools

    /// What the panels show.
    let panels: PanelState

    /// What makes the selection ready, or `nil`.
    var prepare: (() -> Void)?

    var body: some View {
        Menu("Move to Layer") {
            ForEach(tools.session.settledDocument.layers) { layer in
                Button(layer.name.isEmpty ? "Unnamed Layer" : layer.name) {
                    begin()
                    tools.moveSelection(toLayer: layer.id)
                }
            }
            Divider()
            Button("New Layer") {
                begin()
                if let layer = tools.moveSelectionToNewLayer() { panels.startRenaming(layer, in: tools.session) }
            }
        }
    }

    /// Ends what is being typed and makes the selection ready.
    private func begin() {
        panels.finishEditing()
        prepare?()
    }
}
