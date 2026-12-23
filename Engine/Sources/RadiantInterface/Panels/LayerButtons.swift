// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantMap
import SwiftUI

/// The two buttons of a layer: hide and lock.
///
/// Each shows only while it is on or the pointer is over the row. VoiceOver finds both among the row's actions.
struct LayerButtons: View {
    /// The map.
    let session: EditorSession

    /// The layer.
    let layer: MapDocument.ObjectID

    /// Whether the layer is hidden.
    let isHidden: Bool

    /// Whether the layer is locked.
    let isLocked: Bool

    /// Whether the pointer is over the row.
    let isUnderPointer: Bool

    var body: some View {
        HStack(spacing: 0) {
            Button(isLocked ? "Unlock Layer" : "Lock Layer", systemImage: isLocked ? "lock.fill" : "lock.open") {
                session.setLocked(!isLocked, layer: layer)
            }
            .frame(width: isLocked || isUnderPointer ? nil : 0)
            .opacity(isLocked || isUnderPointer ? 1 : 0)
            Button(isHidden ? "Show Layer" : "Hide Layer", systemImage: isHidden ? "eye.slash" : "eye") {
                session.setHidden(!isHidden, layer: layer)
            }
            .frame(width: isHidden || isUnderPointer ? nil : 0)
            .opacity(isHidden || isUnderPointer ? 1 : 0)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(PanelButtonStyle())
    }
}

extension MapTree.Row {
    /// The symbol of what the row stands for.
    var symbol: String {
        switch kind {
        case .layer: "square.3.layers.3d"
        case .group: "square.stack.3d.up"
        case .point where title.lowercased().hasPrefix("light"): "lightbulb.fill"
        case .point where title.lowercased().hasPrefix("info_player"): "figure.stand"
        case .point: "mappin.and.ellipse"
        case .solid: "shippingbox"
        case .brushes: "cube"
        case .brush: "cube.fill"
        case .patch: "water.waves"
        case .unknown: "questionmark.square.dashed"
        }
    }
}
